// TEST ONLY: a stand-in for the Gudea authorization server, following
// "Gudea auth server spec: mini app sign-in". Everything is in memory and
// lost on restart. Not hardened for production. Written as reference code:
// each security check is its own numbered step with the standard it comes
// from, so the backend team can port it to Laravel.
//
// Words used below:
// - Super app session: the login of the Gudea app itself (phone + password).
//   Its access token is the token the app already sends everywhere.
// - Mini app: a web app shown inside the Gudea app (e.g. Events). It has its
//   own backend and is registered here as a "client" with a client_id.
// - Code: a one-time ticket (RFC 6749 section 4.1) the super app asks for and
//   hands to the mini app. The mini app's backend trades it here for an ID
//   token that says who the user is.
// - PKCE (RFC 7636): the mini app backend keeps a random secret (verifier)
//   and only its SHA-256 (challenge) travels with the code request. Only
//   whoever holds the verifier can redeem the code, so a stolen code is
//   worthless.
// - DPoP (RFC 9449): see src/dpop.js. Ties the super app token to a key on
//   the phone, so a copied token cannot be used at the SSO endpoints.
// - private_key_jwt (RFC 7523, OIDC Core section 9): the mini app backend
//   proves who it is by signing a short JWT (a "client assertion") with its
//   private key; we check it against the public keys it publishes (JWKS).
//
// DPoP rollout, phase 1 (spec: "Rolling out DPoP without breaking live
// users"): the login token stays a plain Bearer token for every existing
// endpoint. When the login carries a `DPoP` header, the server only records
// the key's thumbprint (`dpop_jkt`) on the token. The SSO endpoints
// (consent, code, token exchange) are the only ones that demand a proof
// from that key. A token from an old login gets its key recorded later,
// with no new login, at `POST /api/v1/auth/dpop-bind`.

import crypto from 'node:crypto';
import http from 'node:http';
import { createLocalJWKSet, createRemoteJWKSet } from 'jose';
import {
  RateLimiter,
  Router,
  Signer,
  audiences,
  bearerToken,
  nowSeconds,
  oauthError,
  randomToken,
  readForm,
  readJson,
  s256,
  safeEquals,
  sendEmpty,
  sendJson,
  tokenAfterScheme,
  tooManyRequests,
  verifyEs256,
} from './common.js';
import { DpopError, verifyDpopProof } from './dpop.js';

export const SUPER_APP_CLIENT_ID = 'gudea-super-app';

const CODE_LIFETIME = 60; // seconds a code can wait to be redeemed
const TOKEN_LIFETIME = 300; // ID token and mini app access tokens
const SESSION_LIFETIME = 600; // super app access token (short on purpose)
const REFRESH_LIFETIME = 30 * 24 * 3600; // super app refresh token

/**
 * Demo accounts for `POST /api/v1/auth/login`. TEST ONLY: real passwords
 * are stored as bcrypt/argon2 hashes, never as text.
 */
export const DEMO_USERS = [
  {
    id: '123456',
    phone: '07700000000',
    password: 'demo-password',
    name: 'Demo User',
    phone_number: '+9647700000000',
    picture: 'https://eu.ui-avatars.com/api/?name=Demo+User',
  },
  {
    id: '654321',
    phone: '07800000000',
    password: 'demo-password',
    name: 'Second User',
    phone_number: '+9647800000000',
  },
];

/**
 * One registered mini app (spec: "Client registry"). In Laravel this is a
 * row in a `mini_app_clients` table.
 */
export function miniAppClient({
  clientId,
  allowedOrigins,
  jwksUri,
  apiAudience,
  allowedScopes = ['openid', 'profile', 'phone'],
  allowedFlows = ['code', 'exchange'],
  backchannelLogoutUri = null,
  active = true,
}) {
  return {
    clientId,
    allowedOrigins: new Set(allowedOrigins),
    allowedScopes: new Set(allowedScopes),
    allowedFlows: new Set(allowedFlows),
    jwksUri,
    apiAudience,
    backchannelLogoutUri,
    active,
  };
}

export class GudeaAuthServer {
  /**
   * @param {object} options
   * @param {string} options.issuer   e.g. "http://localhost:8081"; goes into every token's `iss`
   * @param {object[]} options.clients  from miniAppClient()
   * @param {number[]} [options.logoutRetryDelaysMs]  waits between back-channel logout tries
   * @param {number} [options.tokenRequestsPerMinute]  per client
   */
  static async create(options) {
    return new GudeaAuthServer(options, await Signer.generate());
  }

  constructor(
    {
      issuer,
      clients,
      // 1 try + 3 retries over about 10 minutes (the spec). Tests pass shorter ones.
      logoutRetryDelaysMs = [10_000, 60_000, 8 * 60_000],
      tokenRequestsPerMinute = 60,
    },
    signer,
  ) {
    this.issuer = issuer;
    this.clients = new Map(clients.map((c) => [c.clientId, c]));
    this.logoutRetryDelaysMs = logoutRetryDelaysMs;
    this.signer = signer;

    // Our own public keys, for checking tokens we issued (userinfo).
    this.ownKeys = createLocalJWKSet(signer.jwks);
    // Each mini app's published keys, fetched and cached by jose.
    this.clientKeys = new Map(); // clientId -> JWKS getter

    // Secret for pairwise user ids (see pairwiseSub).
    this.pairwiseSecret = crypto.randomBytes(32);

    // ── In-memory "tables". A Laravel port keeps these in the database. ──
    // Super app access tokens: token -> session. In Laravel:
    // personal_access_tokens + a nullable `dpop_jkt` column.
    this.sessions = new Map();
    // Super app refresh tokens, stored by SHA-256 (never in clear).
    this.refreshTokens = new Map(); // s256(token) -> { session, expiresAt, rotated }
    // Mini app codes, stored by SHA-256 (never in clear).
    this.codes = new Map(); // s256(code) -> code row
    // Consent the user gave: "userId|clientId" -> Set of scopes.
    this.consent = new Map();
    // Used client assertion ids (jti -> exp), so one cannot be replayed.
    this.seenAssertionJtis = new Map();
    // Used DPoP proof ids (jti -> forget-after).
    this.seenDpopJtis = new Map();
    // Ids (jti) of tokens revoked because their code was replayed or
    // their super app session ended.
    this.revokedTokenIds = new Set();
    // Flow A access tokens that may read userinfo: jti -> { userId, scopes }.
    this.userinfoGrants = new Map();

    // ── Rate limits ──
    this.tokenLimit = new RateLimiter(tokenRequestsPerMinute); // per client
    this.codeLimit = new RateLimiter(10); // per user per client
    this.bindLimit = new RateLimiter(5); // per token
    this.loginLimit = new RateLimiter(10); // per phone number
  }

  get tokenEndpoint() {
    return `${this.issuer}/api/v1/oauth/token`;
  }

  /**
   * The only audience of the access token that comes with a mini app login
   * (Flow A): it is good for Gudea's userinfo and nothing else, so a mini
   * app API never accepts it as if it were a Flow B token.
   */
  get userinfoEndpoint() {
    return `${this.issuer}/api/v1/oauth/userinfo`;
  }

  /** The `(req, res)` handler with every route. */
  get handler() {
    const r = new Router('gudea');
    r.get('/.well-known/openid-configuration', (req, res) => this.discovery(req, res));
    r.get('/api/v1/oauth/jwks', (req, res) =>
      sendJson(res, 200, this.signer.jwks, { 'cache-control': 'max-age=600' }),
    );
    r.post('/api/v1/auth/login', (req, res) => this.login(req, res));
    r.post('/api/v1/auth/logout', (req, res) => this.logout(req, res));
    r.post('/api/v1/auth/dpop-bind', (req, res) => this.dpopBind(req, res));
    r.post('/api/v1/oauth/mini-app/consent', (req, res) => this.recordConsent(req, res));
    r.delete('/api/v1/oauth/mini-app/consent/:clientId', (req, res, p) =>
      this.revokeConsent(req, res, p.clientId),
    );
    r.post('/api/v1/oauth/mini-app/code', (req, res) => this.issueCode(req, res));
    r.post('/api/v1/oauth/token', (req, res) => this.token(req, res));
    r.get('/api/v1/oauth/userinfo', (req, res) => this.userinfo(req, res));
    return r.handle;
  }

  // ─── Discovery (OpenID Connect Discovery 1.0) ─────────────────────────

  discovery(req, res) {
    sendJson(res, 200, {
      issuer: this.issuer,
      token_endpoint: this.tokenEndpoint,
      jwks_uri: `${this.issuer}/api/v1/oauth/jwks`,
      userinfo_endpoint: this.userinfoEndpoint,
      grant_types_supported: [
        'authorization_code',
        'refresh_token',
        'urn:ietf:params:oauth:grant-type:token-exchange',
      ],
      token_endpoint_auth_methods_supported: ['private_key_jwt'],
      token_endpoint_auth_signing_alg_values_supported: ['ES256'],
      code_challenge_methods_supported: ['S256'],
      id_token_signing_alg_values_supported: ['ES256'],
      dpop_signing_alg_values_supported: ['ES256'],
      subject_types_supported: ['pairwise'],
      backchannel_logout_supported: true,
      backchannel_logout_session_supported: true,
    });
  }

  // ─── DPoP helpers ─────────────────────────────────────────────────────

  /**
   * Checks this request's `DPoP` proof and returns the key thumbprint, or
   * throws DpopError. `htu` is OUR public URL for the path, never a value
   * taken from the request's Host header (an attacker controls that).
   */
  checkProof(req, accessToken) {
    const path = new URL(req.url, 'http://x').pathname;
    return verifyDpopProof(req.headers.dpop, {
      method: req.method,
      url: `${this.issuer}${path}`,
      seenJtis: this.seenDpopJtis,
      accessToken,
    });
  }

  /**
   * The super app session for an SSO endpoint, or null after replying 401.
   *
   * Phase 1: the app sends its usual `Authorization: Bearer <token>`;
   * `DPoP <token>` (the RFC 9449 section 7.1 scheme) is accepted too, for
   * phase 3. Either way the request needs a proof from the recorded key.
   */
  async ssoSession(req, res) {
    const token = tokenAfterScheme(req, ['bearer', 'dpop']);
    const session = token ? this.sessions.get(token) : undefined;

    // Step 1. A live session.
    if (!session || session.ended || nowSeconds() > session.expiresAt) {
      oauthError(res, 401, 'invalid_token');
      return null;
    }
    // Step 2. A token with no recorded key never reaches the SSO endpoints:
    //   there is nothing to prove. This exact reply is the app's ONLY signal
    //   to call /api/v1/auth/dpop-bind once and retry once (else log in).
    //   Unknown or expired tokens (step 1) never carry the flag.
    if (session.jkt === null) {
      sendJson(
        res,
        401,
        {
          error: 'invalid_token',
          error_description: 'token not bound to a key',
          dpop_bind_required: true,
        },
        // RFC 9449 section 7.1 / RFC 6750 section 3: say which scheme and why.
        { 'www-authenticate': 'DPoP error="invalid_token", error_description="token not bound to a key"' },
      );
      return null;
    }
    // Step 3. A valid proof (with `ath` for this token) signed by the SAME
    //   key that was recorded (RFC 9449 section 7.1: the key must match the
    //   token's bound key).
    try {
      const jkt = await this.checkProof(req, token);
      if (jkt !== session.jkt) throw new DpopError('another key');
    } catch (error) {
      if (!(error instanceof DpopError)) throw error;
      oauthError(res, 401, 'invalid_dpop_proof');
      return null;
    }
    return session;
  }

  // ─── Super app login (the app's existing endpoint) ────────────────────

  /**
   * POST /api/v1/auth/login  {"phone": "...", "password": "..."}
   *
   * Backward compatible: with no `DPoP` header at all this is the old login
   * (what the app in the stores does today). With one, the key's thumbprint
   * is recorded on the token and the reply says `dpop_bound: true`. A
   * header that is present but bad is a 401: it never falls back to a
   * plain login, so an attacker cannot strip the binding.
   *
   * Reply shape copies the UAT login (`user.token`, token_type "bearer").
   */
  async login(req, res) {
    // Step 1. If a DPoP header came, it must be a valid proof.
    let jkt = null;
    if (req.headers.dpop !== undefined) {
      try {
        jkt = await this.checkProof(req);
      } catch (error) {
        if (!(error instanceof DpopError)) throw error;
        return oauthError(res, 401, 'invalid_dpop_proof');
      }
    }

    // Step 2. Phone and password (rate limited per phone number).
    const body = await readJson(req);
    const phone = String(body.phone ?? '').trim();
    const password = String(body.password ?? '');
    if (!phone || !password) {
      return oauthError(res, 422, 'invalid_request', 'phone and password required');
    }
    if (!this.loginLimit.allow(phone)) return tooManyRequests(res);
    const user = DEMO_USERS.find((u) => u.phone === phone);
    if (!user || !safeEquals(password, user.password)) {
      // Same reply for "no such phone" and "wrong password".
      return oauthError(res, 401, 'invalid_credentials');
    }

    // Step 3. A new session with its tokens.
    const now = nowSeconds();
    const session = {
      userId: user.id,
      id: randomToken(12), // session id: the `sid` claim in mini app tokens
      authTime: now,
      expiresAt: now + SESSION_LIFETIME,
      jkt, // null for an app version without DPoP
      ended: false,
    };
    const { accessToken, refreshToken } = this.issueSuperAppTokens(session, now + REFRESH_LIFETIME);
    const reply = {
      user: { id: user.id, name: user.name, phone: user.phone, token: accessToken },
      // Phase 1: still a Bearer token for every existing endpoint.
      token_type: 'bearer',
      expires_in: SESSION_LIFETIME,
      refresh_token: refreshToken,
    };
    // Tells the app its key was recorded (so it can skip /auth/dpop-bind).
    if (jkt !== null) reply.dpop_bound = true;
    sendJson(res, 200, reply);
  }

  /** Stores a new access token + refresh token for `session`. */
  issueSuperAppTokens(session, refreshExpiresAt) {
    const accessToken = randomToken();
    const refreshToken = randomToken();
    this.sessions.set(accessToken, session);
    this.refreshTokens.set(s256(refreshToken), {
      session,
      expiresAt: refreshExpiresAt,
      rotated: false,
    });
    return { accessToken, refreshToken };
  }

  /**
   * POST /api/v1/auth/logout  (Authorization: Bearer <token>)
   * An ordinary app endpoint, so in phase 1 no proof is needed.
   */
  async logout(req, res) {
    const token = tokenAfterScheme(req, ['bearer', 'dpop']);
    const session = token ? this.sessions.get(token) : undefined;
    if (!session || session.ended) return oauthError(res, 401, 'invalid_token');
    this.endSession(session.id);
    sendEmpty(res, 204);
  }

  /**
   * Ends a super app session everywhere: every token of the session dies,
   * unredeemed codes can no longer be used, tokens made from the session's
   * codes are revoked, and each mini app that got a login hears about it by
   * back-channel logout (OIDC Back-Channel Logout 1.0).
   */
  endSession(sessionId) {
    for (const s of this.sessions.values()) if (s.id === sessionId) s.ended = true;
    const clientsToTell = new Map(); // clientId -> userId
    for (const code of this.codes.values()) {
      if (code.sessionId !== sessionId) continue;
      for (const jti of code.issuedTokenIds) this.revokedTokenIds.add(jti);
      if (code.state === 'used') clientsToTell.set(code.clientId, code.userId);
      if (code.state === 'new') code.state = 'dead';
    }
    for (const [clientId, userId] of clientsToTell) {
      // Not awaited: retries can take minutes.
      this.sendBackchannelLogout(clientId, userId, sessionId);
    }
  }

  // ─── Record the DPoP key on an existing token (rollout phase 1) ───────

  /**
   * POST /api/v1/auth/dpop-bind
   *   Authorization: Bearer <token from an old login>
   *   DPoP: <proof whose `ath` is the hash of that token>
   *
   * Lets an updated app use SSO with no new login. The token itself does
   * not change.
   * - no key yet: record this one, 200.
   * - already this key: 200 again (safe retry after a lost reply).
   * - another key: 401 and a security log. The token may have leaked; the
   *   app should sign the user out and log in again.
   */
  async dpopBind(req, res) {
    // Step 1. A live session from a plain Bearer token.
    const token = bearerToken(req);
    const session = token ? this.sessions.get(token) : undefined;
    if (!session || session.ended || nowSeconds() > session.expiresAt) {
      return oauthError(res, 401, 'invalid_token');
    }
    // Step 2. At most 5 tries per token per minute.
    if (!this.bindLimit.allow(s256(token))) return tooManyRequests(res);
    // Step 3. A valid proof made for THIS token (`ath`, RFC 9449 4.3).
    let jkt;
    try {
      jkt = await this.checkProof(req, token);
    } catch (error) {
      if (!(error instanceof DpopError)) throw error;
      return oauthError(res, 401, 'invalid_dpop_proof');
    }
    // Step 4. Record once; never replace a recorded key.
    //   In SQL: UPDATE ... SET dpop_jkt = ? WHERE id = ? AND dpop_jkt IS NULL,
    //   then re-read: equal to ours = 200, different = 401.
    if (session.jkt !== null && session.jkt !== jkt) {
      console.warn('[gudea] SECURITY: token already bound to another DPoP key');
      return oauthError(res, 401, 'invalid_token', 'bound to another key');
    }
    session.jkt = jkt;
    sendJson(res, 200, { dpop_bound: true });
  }

  // ─── Consent ──────────────────────────────────────────────────────────

  /**
   * POST /api/v1/oauth/mini-app/consent  {"client_id", "scope"}
   * Records what the user agreed to share. The code endpoint checks it
   * here on the server; it never trusts the phone's word for it.
   */
  async recordConsent(req, res) {
    const session = await this.ssoSession(req, res);
    if (!session) return;
    const body = await readJson(req);
    const client = this.clients.get(String(body.client_id));
    if (!client || !client.active) return oauthError(res, 400, 'invalid_client');
    const scopes = parseScopes(body.scope);
    if (![...scopes].every((s) => client.allowedScopes.has(s))) {
      return oauthError(res, 400, 'invalid_scope');
    }
    const key = `${session.userId}|${client.clientId}`;
    this.consent.set(key, new Set([...(this.consent.get(key) ?? []), ...scopes]));
    sendEmpty(res, 204);
  }

  /** DELETE /api/v1/oauth/mini-app/consent/{clientId}: the user disconnects a mini app. */
  async revokeConsent(req, res, clientId) {
    const session = await this.ssoSession(req, res);
    if (!session) return;
    this.consent.delete(`${session.userId}|${clientId}`);
    for (const code of this.codes.values()) {
      if (code.userId !== session.userId || code.clientId !== clientId) continue;
      for (const jti of code.issuedTokenIds) this.revokedTokenIds.add(jti);
      if (code.state === 'new') code.state = 'dead';
    }
    this.sendBackchannelLogout(clientId, session.userId, session.id);
    sendEmpty(res, 204);
  }

  // ─── Issue a mini app code ────────────────────────────────────────────

  /**
   * POST /api/v1/oauth/mini-app/code
   *   {"client_id", "scope", "code_challenge", "code_challenge_method": "S256",
   *    "nonce", "origin"}
   * Called by the super app. The code goes to the mini app, whose backend
   * redeems it at the token endpoint.
   */
  async issueCode(req, res) {
    // Step 1. The super app session, with a DPoP proof from its key.
    const session = await this.ssoSession(req, res);
    if (!session) return;
    const body = await readJson(req);

    // Step 2. The client: registered, active, allowed to use codes.
    const client = this.clients.get(String(body.client_id));
    if (!client || !client.active || !client.allowedFlows.has('code')) {
      return oauthError(res, 400, 'invalid_client');
    }

    // Step 3. The origin the super app loaded the mini app from must be one
    //   registered for this client, so a code is never made for a page
    //   pretending to be the mini app.
    if (!client.allowedOrigins.has(String(body.origin))) {
      console.warn(`[gudea] SECURITY: code request for ${client.clientId} from an unregistered origin`);
      return oauthError(res, 400, 'invalid_request', 'origin not registered for this client');
    }

    // Step 4. Scopes: must include `openid` (OIDC Core 3.1.2.1) and stay
    //   inside what the registry allows.
    const scopes = parseScopes(body.scope);
    if (!scopes.has('openid') || ![...scopes].every((s) => client.allowedScopes.has(s))) {
      return oauthError(res, 400, 'invalid_scope');
    }

    // Step 5. Consent recorded on THIS server covers every scope.
    const consented = this.consent.get(`${session.userId}|${client.clientId}`) ?? new Set();
    if (![...scopes].every((s) => consented.has(s))) {
      return oauthError(res, 403, 'consent_required');
    }

    // Step 6. PKCE with S256 only (RFC 7636 section 4.2; "plain" is refused
    //   because the challenge would then equal the secret, section 7.2).
    //   A S256 challenge is always 43 base64url characters. The nonce
    //   (OIDC Core 3.1.2.1) goes into the ID token so the mini app backend
    //   can tell the token belongs to the login it started.
    const challenge = String(body.code_challenge ?? '');
    const nonce = String(body.nonce ?? '');
    if (
      body.code_challenge_method !== 'S256' ||
      !/^[A-Za-z0-9_-]{43}$/.test(challenge) ||
      !/^[A-Za-z0-9._~-]{16,128}$/.test(nonce)
    ) {
      return oauthError(res, 400, 'invalid_request', 'S256 code_challenge and nonce required');
    }

    // Step 7. Rate limit: 10 codes per user per client per minute.
    if (!this.codeLimit.allow(`${session.userId}|${client.clientId}`)) {
      return tooManyRequests(res);
    }

    // Step 8. A random code, stored only as its SHA-256, valid 60 seconds.
    const code = randomToken();
    const now = nowSeconds();
    this.codes.set(s256(code), {
      clientId: client.clientId,
      userId: session.userId,
      scope: [...scopes].join(' '),
      challenge,
      nonce,
      sessionId: session.id,
      authTime: session.authTime,
      expiresAt: now + CODE_LIFETIME,
      state: 'new', // new -> used | dead
      issuedTokenIds: [],
    });
    sendJson(res, 200, { code, expires_in: CODE_LIFETIME, scope: [...scopes].join(' ') });
  }

  // ─── Token endpoint (RFC 6749 section 3.2) ────────────────────────────

  /** POST /api/v1/oauth/token  (application/x-www-form-urlencoded) */
  async token(req, res) {
    const form = await readForm(req);
    if (!this.tokenLimit.allow(String(form.client_id))) {
      console.warn(`[gudea] SECURITY: token endpoint rate limit for ${form.client_id}`);
      return tooManyRequests(res);
    }
    switch (form.grant_type) {
      case 'authorization_code':
        return this.redeemCode(res, form);
      case 'refresh_token':
        return this.refresh(req, res, form);
      case 'urn:ietf:params:oauth:grant-type:token-exchange':
        return this.exchange(req, res, form);
      default:
        return oauthError(res, 400, 'unsupported_grant_type');
    }
  }

  /**
   * Super app refresh with rotation (OAuth 2.0 Security BCP, RFC 9700
   * section 4.14.2): each refresh token works once and comes back new.
   *
   * Reuse of an old refresh token means it was copied, so the whole session
   * ends, but ONLY when the reuse comes with a valid DPoP proof from the
   * session's key. Otherwise anyone holding a leaked old token could log
   * the user out everywhere.
   */
  async refresh(req, res, form) {
    // Step 1. Only the super app refreshes here.
    if (form.client_id !== SUPER_APP_CLIENT_ID) return oauthError(res, 401, 'invalid_client');

    // Step 2. A known, unexpired refresh token (looked up by its hash).
    const row = this.refreshTokens.get(s256(form.refresh_token ?? ''));
    if (!row || nowSeconds() > row.expiresAt) return oauthError(res, 400, 'invalid_grant');
    const session = row.session;

    // Step 3. Bound session: the proof must come from the bound key
    //   (RFC 9449 section 5: refresh tokens of a DPoP client are bound too).
    //   An old unbound session refreshes the old way, with no proof.
    if (session.jkt !== null) {
      try {
        const jkt = await this.checkProof(req);
        if (jkt !== session.jkt) throw new DpopError('another key');
      } catch (error) {
        if (!(error instanceof DpopError)) throw error;
        console.warn('[gudea] SECURITY: refresh without a valid DPoP proof; session left alone');
        return oauthError(res, 400, 'invalid_grant');
      }
    }

    // Step 4. Reuse detection.
    if (row.rotated) {
      console.warn('[gudea] SECURITY: refresh token reused; ending the session');
      this.endSession(session.id);
      return oauthError(res, 400, 'invalid_grant');
    }
    if (session.ended) return oauthError(res, 400, 'invalid_grant');

    // Step 5. Rotate: the old one is spent, the new pair keeps the same
    //   session id, user, login time, key and the ORIGINAL refresh expiry
    //   (so a session cannot be stretched forever).
    row.rotated = true;
    const fresh = { ...session, expiresAt: nowSeconds() + SESSION_LIFETIME, ended: false };
    const { accessToken, refreshToken } = this.issueSuperAppTokens(fresh, row.expiresAt);
    const reply = {
      access_token: accessToken,
      token_type: 'bearer',
      expires_in: SESSION_LIFETIME,
      refresh_token: refreshToken,
    };
    if (fresh.jkt !== null) reply.dpop_bound = true;
    sendJson(res, 200, reply);
  }

  /**
   * Flow A: the mini app backend redeems a code.
   *   grant_type=authorization_code, code, code_verifier, client_id,
   *   client_assertion_type, client_assertion
   */
  async redeemCode(res, form) {
    // Step 1. Client authentication with private_key_jwt.
    const client = await this.authenticateClient(form);
    if (!client) return oauthError(res, 401, 'invalid_client');

    // Step 2. The code: known, for this client, not expired. Every failure
    //   from here on is the same `invalid_grant` (RFC 6749 section 5.2), so
    //   the caller learns nothing about why.
    const code = this.codes.get(s256(form.code ?? ''));
    if (!code || code.clientId !== client.clientId || nowSeconds() > code.expiresAt) {
      return oauthError(res, 400, 'invalid_grant');
    }

    // Step 3. PKCE (RFC 7636 section 4.6): SHA-256 of the verifier must
    //   equal the challenge sent with the code request. Verifier length is
    //   43 to 128 characters (section 4.1).
    const verifier = form.code_verifier ?? '';
    if (verifier.length < 43 || verifier.length > 128 || !safeEquals(s256(verifier), code.challenge)) {
      return oauthError(res, 400, 'invalid_grant');
    }

    // Step 4. One use only (RFC 6749 section 4.1.2). If the code was
    //   already used, someone is replaying it: revoke every token the first
    //   use produced. This server is one process, so check-and-set is
    //   atomic here; with a database use
    //   `UPDATE codes SET used_at = now() WHERE id = ? AND used_at IS NULL`
    //   and treat "0 rows changed" as a replay.
    if (code.state === 'dead') return oauthError(res, 400, 'invalid_grant');
    if (code.state === 'used') {
      for (const jti of code.issuedTokenIds) this.revokedTokenIds.add(jti);
      console.warn(
        `[gudea] SECURITY: code replay for ${client.clientId}; revoked ${code.issuedTokenIds.length} tokens`,
      );
      return oauthError(res, 400, 'invalid_grant');
    }
    code.state = 'used';

    // Step 5. The super app session behind the code is still alive.
    const alive = [...this.sessions.values()].some((s) => s.id === code.sessionId && !s.ended);
    if (!alive) return oauthError(res, 400, 'invalid_grant');

    // Step 6. The ID token (OIDC Core section 2): who the user is, for
    //   this client only (`aud`), with the nonce from the code request.
    const now = nowSeconds();
    const sub = this.pairwiseSub(client.clientId, code.userId);
    const scopes = new Set(code.scope.split(' '));
    const idJti = randomToken(16);
    const atJti = randomToken(16);
    code.issuedTokenIds.push(idJti, atJti);
    const idToken = await this.signer.sign({
      iss: this.issuer,
      sub,
      aud: client.clientId,
      azp: client.clientId,
      iat: now,
      exp: now + TOKEN_LIFETIME,
      auth_time: code.authTime,
      nonce: code.nonce,
      sid: code.sessionId,
      jti: idJti,
      ...profileClaims(code.userId, scopes),
    });

    // Step 7. The access token's only audience is Gudea's userinfo. The ID
    //   token already carries the identity; this one exists because
    //   RFC 6749 section 5.1 requires an access token in the reply.
    const accessToken = await this.accessToken({
      client, sub, scope: code.scope, sid: code.sessionId, jti: atJti, now,
      audience: this.userinfoEndpoint,
    });
    this.userinfoGrants.set(atJti, { userId: code.userId, scopes });

    sendJson(res, 200, {
      id_token: idToken,
      access_token: accessToken,
      token_type: 'Bearer',
      expires_in: TOKEN_LIFETIME,
      scope: code.scope,
    });
  }

  /**
   * private_key_jwt (RFC 7523 section 3, OIDC Core section 9). Returns the
   * client, or null for any problem.
   */
  async authenticateClient(form) {
    // a. A known, active client using the JWT assertion type.
    const client = this.clients.get(String(form.client_id));
    if (
      !client ||
      !client.active ||
      form.client_assertion_type !== 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer'
    ) {
      return null;
    }
    try {
      // b. Signature by one of the keys the client publishes (its JWKS
      //    URL is from OUR registry, never from the request). ES256 only.
      //    `exp` is checked with no clock leeway.
      let keys = this.clientKeys.get(client.clientId);
      if (!keys) {
        keys = createRemoteJWKSet(new URL(client.jwksUri));
        this.clientKeys.set(client.clientId, keys);
      }
      const c = await verifyEs256(form.client_assertion ?? '', keys, { clockTolerance: 0 });
      // c. iss and sub are both the client id (RFC 7523 3, items 1-2).
      if (c.iss !== client.clientId || c.sub !== client.clientId) throw new Error('iss/sub');
      // d. aud names us: the token endpoint URL or the issuer (item 3).
      const aud = audiences(c);
      if (!aud.includes(this.tokenEndpoint) && !aud.includes(this.issuer)) throw new Error('aud');
      // e. Short-lived: at most 5 minutes from iat to exp.
      if (typeof c.iat !== 'number' || c.exp - c.iat > 300) throw new Error('lifetime');
      // f. jti never seen before (item 7): an assertion works once.
      if (typeof c.jti !== 'string' || c.jti === '') throw new Error('jti');
      const now = nowSeconds();
      for (const [jti, exp] of this.seenAssertionJtis) if (exp < now) this.seenAssertionJtis.delete(jti);
      if (this.seenAssertionJtis.has(c.jti)) throw new Error('jti replay');
      this.seenAssertionJtis.set(c.jti, c.exp);
      return client;
    } catch {
      return null;
    }
  }

  /**
   * Flow B: token exchange (RFC 8693) for a mini app with no backend of its
   * own. The super app trades its session token for a short access token
   * that only the mini app's API accepts.
   *   grant_type=urn:ietf:params:oauth:grant-type:token-exchange,
   *   client_id=gudea-super-app, subject_token, subject_token_type,
   *   audience=<mini app client id>, scope
   */
  async exchange(req, res, form) {
    // Step 1. Only the super app exchanges tokens.
    if (form.client_id !== SUPER_APP_CLIENT_ID) return oauthError(res, 401, 'invalid_client');
    // Step 2. The subject token is a super app access token (RFC 8693 2.1).
    if (form.subject_token_type !== 'urn:ietf:params:oauth:token-type:access_token') {
      return oauthError(res, 400, 'invalid_request');
    }
    const session = this.sessions.get(form.subject_token ?? '');
    if (!session || session.ended || nowSeconds() > session.expiresAt) {
      return oauthError(res, 400, 'invalid_grant');
    }
    // Step 3. The subject token is DPoP-bound: the proof must come from its
    //   key. An unbound token (jkt null) can never match.
    try {
      const jkt = await this.checkProof(req);
      if (session.jkt === null || jkt !== session.jkt) throw new DpopError('key');
    } catch (error) {
      if (!(error instanceof DpopError)) throw error;
      return oauthError(res, 401, 'invalid_dpop_proof');
    }
    // Step 4. The target mini app: registered, active, allowed Flow B.
    const client = this.clients.get(String(form.audience));
    if (!client || !client.active || !client.allowedFlows.has('exchange')) {
      return oauthError(res, 400, 'invalid_target');
    }
    // Step 5. Scopes within the registry and within recorded consent.
    const scopes = parseScopes(form.scope);
    if (![...scopes].every((s) => client.allowedScopes.has(s))) {
      return oauthError(res, 400, 'invalid_scope');
    }
    const consented = this.consent.get(`${session.userId}|${client.clientId}`) ?? new Set();
    if (![...scopes].every((s) => consented.has(s))) return oauthError(res, 403, 'consent_required');

    // Step 6. The token: audience = the mini app's API, `act` says the super
    //   app asked for it (RFC 8693 section 4.1). No refresh token.
    const now = nowSeconds();
    const jti = randomToken(16);
    const scope = [...scopes].join(' ');
    const token = await this.accessToken({
      client,
      sub: this.pairwiseSub(client.clientId, session.userId),
      scope, sid: session.id, jti, now,
      actor: SUPER_APP_CLIENT_ID,
    });
    // Remembered like a used code, so ending the session revokes it and
    // tells the mini app.
    this.codes.set(`exchange:${jti}`, {
      clientId: client.clientId, userId: session.userId, scope,
      challenge: '', nonce: '', sessionId: session.id, authTime: now,
      expiresAt: now, state: 'used', issuedTokenIds: [jti],
    });
    sendJson(res, 200, {
      access_token: token,
      issued_token_type: 'urn:ietf:params:oauth:token-type:access_token',
      token_type: 'Bearer',
      expires_in: TOKEN_LIFETIME,
      scope,
    });
  }

  /** A JWT access token in the RFC 9068 profile (header typ `at+jwt`). */
  accessToken({ client, sub, scope, sid, jti, now, actor, audience }) {
    const claims = {
      iss: this.issuer,
      sub,
      aud: audience ?? client.apiAudience,
      client_id: client.clientId,
      scope,
      iat: now,
      exp: now + TOKEN_LIFETIME,
      jti,
      sid,
    };
    if (actor) claims.act = { sub: actor };
    return this.signer.sign(claims, 'at+jwt');
  }

  // ─── Userinfo (OIDC Core section 5.3) ─────────────────────────────────

  /**
   * GET /api/v1/oauth/userinfo  (Authorization: Bearer <Flow A access token>)
   * Refuses any token not issued for this endpoint (Flow B tokens included).
   */
  async userinfo(req, res) {
    try {
      const token = bearerToken(req);
      if (!token) throw new Error('no token');
      // a. Our signature, ES256, header typ at+jwt (RFC 9068 section 4).
      const c = await verifyEs256(token, this.ownKeys, { typ: 'at+jwt' });
      // b. Our issuer, and this endpoint as audience.
      if (c.iss !== this.issuer) throw new Error('iss');
      if (!audiences(c).includes(this.userinfoEndpoint)) throw new Error('aud');
      // c. Issued as a Flow A token and not revoked since.
      const grant = this.userinfoGrants.get(c.jti);
      if (!grant || this.revokedTokenIds.has(c.jti)) throw new Error('revoked');
      sendJson(res, 200, { sub: c.sub, ...profileClaims(grant.userId, grant.scopes) });
    } catch {
      // RFC 6750 section 3: say why in WWW-Authenticate, nothing more.
      sendEmpty(res, 401, { 'www-authenticate': 'Bearer error="invalid_token"' });
    }
  }

  // ─── Back-channel logout (OIDC Back-Channel Logout 1.0) ───────────────

  /**
   * Tells one mini app backend that a session ended, with retries.
   * Resolves when delivered or after the last retry. Public for tests.
   */
  async sendBackchannelLogout(clientId, userId, sid) {
    const client = this.clients.get(clientId);
    if (!client?.backchannelLogoutUri) return;
    const now = nowSeconds();
    // The logout token (section 2.4): no nonce, an `events` claim, typ logout+jwt.
    const logoutToken = await this.signer.sign(
      {
        iss: this.issuer,
        aud: client.clientId,
        iat: now,
        exp: now + 120,
        jti: randomToken(16),
        sub: this.pairwiseSub(client.clientId, userId),
        sid,
        events: { 'http://schemas.openid.net/event/backchannel-logout': {} },
      },
      'logout+jwt',
    );
    for (let attempt = 0; ; attempt++) {
      try {
        const reply = await fetch(client.backchannelLogoutUri, {
          method: 'POST',
          body: new URLSearchParams({ logout_token: logoutToken }),
          signal: AbortSignal.timeout(5000),
        });
        if (reply.status === 200) return;
      } catch {
        // unreachable or timed out: retry below
      }
      if (attempt >= this.logoutRetryDelaysMs.length) break;
      await new Promise((done) => setTimeout(done, this.logoutRetryDelaysMs[attempt]));
    }
    console.warn(`[gudea] back-channel logout to ${client.clientId} failed`);
  }

  // ─── Helpers ──────────────────────────────────────────────────────────

  /**
   * A pairwise subject id (OIDC Core section 8.1): each mini app sees a
   * different, stable id for the same user, so two mini apps cannot match
   * their users by id. HMAC-SHA256(secret, clientId|userId).
   */
  pairwiseSub(clientId, userId) {
    return crypto
      .createHmac('sha256', this.pairwiseSecret)
      .update(`${clientId}|${userId}`)
      .digest('base64url');
  }
}

/** The profile claims for these scopes (OIDC Core section 5.4). */
function profileClaims(userId, scopes) {
  const user = DEMO_USERS.find((u) => u.id === userId) ?? {
    name: `Test user ${userId}`,
    phone_number: '+9640000000000',
  };
  const claims = {};
  if (scopes.has('profile')) {
    claims.name = user.name;
    if (user.picture) claims.picture = user.picture;
  }
  if (scopes.has('phone')) {
    claims.phone_number = user.phone_number;
    claims.phone_number_verified = true;
  }
  return claims;
}

/** "openid  profile" -> Set {"openid", "profile"} */
function parseScopes(value) {
  return new Set(String(value ?? '').split(' ').map((s) => s.trim()).filter(Boolean));
}

/** Starts the server on `port` (0 = any free port). This machine only. Resolves to the http.Server. */
export function serveGudea(server, port, host = '127.0.0.1') {
  return new Promise((resolve) => {
    const httpServer = http.createServer(server.handler);
    httpServer.listen(port, host, () => resolve(httpServer));
  });
}
