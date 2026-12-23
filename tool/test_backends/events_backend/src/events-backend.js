// TEST ONLY: a stand-in for the Events mini app backend, following
// "Mini app backend spec: sign in with Gudea". In memory, not hardened.
//
// What a mini app backend does in the sign-in:
//   1. /start     makes a PKCE verifier and a nonce, keeps them, and gives
//                 the frontend only the challenge (a hash) and the nonce.
//   2. (frontend) asks the super app for a code with that challenge + nonce.
//   3. /complete  trades the code at Gudea's token endpoint, proving who it
//                 is with a signed client assertion and showing the verifier,
//                 then checks the ID token and opens its OWN session.
//   4. /backchannel-logout  Gudea calls this when the user signs out of the
//                 super app; the matching sessions end here.

import http from 'node:http';
import { createRemoteJWKSet } from 'jose';
import {
  RateLimiter,
  Router,
  Signer,
  audiences,
  bearerToken,
  clientIp,
  nowSeconds,
  randomToken,
  readForm,
  readJson,
  s256,
  safeEquals,
  sendEmpty,
  sendJson,
  tooManyRequests,
  verifyEs256,
} from './common.js';

const LOGIN_LIFETIME = 300; // seconds a started login may wait
const SESSION_LIFETIME = 12 * 3600; // this backend's own session

/** Dev default: only local web origins may call this API from a browser. */
function isLocalOrigin(origin) {
  try {
    const host = new URL(origin).hostname;
    return host === 'localhost' || host === '127.0.0.1' || host === '10.0.2.2';
  } catch {
    return false;
  }
}

export class EventsBackend {
  /**
   * @param {object} options
   * @param {string} options.publicUrl    this backend's URL; also the API
   *                                      audience Flow B tokens must name
   * @param {string} options.gudeaIssuer  e.g. "http://localhost:8081"
   * @param {string} options.clientId     this mini app's client_id at Gudea
   */
  static async create(options) {
    return new EventsBackend(options, await Signer.generate());
  }

  constructor(
    {
      publicUrl,
      gudeaIssuer,
      clientId,
      allowOrigin = isLocalOrigin,
      startsPerMinute = 20,
      logoutCallsPerMinute = 60,
    },
    signer,
  ) {
    this.publicUrl = publicUrl;
    this.gudeaIssuer = gudeaIssuer;
    this.clientId = clientId;
    this.allowOrigin = allowOrigin;
    // The key this backend signs client assertions with. Its public half is
    // published at /.well-known/jwks.json and registered at Gudea.
    this.signer = signer;

    this.logins = new Map(); // loginId -> { verifier, nonce, expiresAt }
    this.sessions = new Map(); // session token -> { user, sid, expiresAt }
    this.seenLogoutJtis = new Set();
    this.gudeaConfig = null; // discovery document, read once
    this.gudeaKeys = null; // Gudea's JWKS, fetched and cached by jose

    // `start` creates server state, so it is limited per IP (spec: 20/min).
    this.startLimit = new RateLimiter(startsPerMinute);
    // The back-channel logout endpoint is public: limit junk per IP.
    this.logoutLimit = new RateLimiter(logoutCallsPerMinute);
  }

  get handler() {
    const r = new Router('events');
    r.get('/.well-known/jwks.json', (req, res) =>
      sendJson(res, 200, this.signer.jwks, { 'cache-control': 'max-age=600' }),
    );
    r.post('/api/v1/auth/super-app/start', (req, res) => this.start(req, res));
    r.post('/api/v1/auth/super-app/complete', (req, res) => this.complete(req, res));
    r.post('/api/v1/auth/super-app/backchannel-logout', (req, res) => this.backchannelLogout(req, res));
    r.post('/api/v1/auth/logout', (req, res) => this.logout(req, res));
    r.get('/api/v1/me', (req, res) => this.me(req, res));
    r.get('/api/v1/token-info', (req, res) => this.tokenInfo(req, res));
    return (req, res) => this.withCors(req, res, r.handle);
  }

  /** CORS: only the mini app's own web origin may call from a browser. */
  withCors(req, res, next) {
    const origin = req.headers.origin;
    if (origin && this.allowOrigin(origin)) {
      res.setHeader('access-control-allow-origin', origin);
      res.setHeader('access-control-allow-headers', 'authorization, content-type');
      res.setHeader('access-control-allow-methods', 'GET, POST, DELETE, OPTIONS');
      res.setHeader('vary', 'origin');
    }
    if (req.method === 'OPTIONS') return sendEmpty(res, 204);
    return next(req, res);
  }

  /**
   * Gudea's discovery document, read once and kept (OIDC Discovery 1.0).
   * The issuer and JWKS URL come from OUR config, never from a token.
   */
  async gudea() {
    if (this.gudeaConfig) return this.gudeaConfig;
    const reply = await fetch(`${this.gudeaIssuer}/.well-known/openid-configuration`, {
      signal: AbortSignal.timeout(10_000),
    });
    const config = await reply.json();
    // Discovery section 4.3: the issuer in the document must be exactly ours.
    if (config.issuer !== this.gudeaIssuer) throw new Error('issuer mismatch in discovery');
    this.gudeaKeys = createRemoteJWKSet(new URL(config.jwks_uri));
    this.gudeaConfig = config;
    return config;
  }

  // ─── 1. Start a login ─────────────────────────────────────────────────

  /**
   * POST /api/v1/auth/super-app/start
   * Reply: {"loginId", "codeChallenge", "nonce"}. The verifier never
   * leaves this server.
   */
  start(req, res) {
    if (!this.startLimit.allow(clientIp(req))) return tooManyRequests(res);
    const now = nowSeconds();
    for (const [id, login] of this.logins) if (login.expiresAt < now) this.logins.delete(id);

    // PKCE (RFC 7636 section 4.1): 32 random bytes = 43 characters.
    const verifier = randomToken(32);
    const nonce = randomToken(32);
    const loginId = `lg_${randomToken(16)}`;
    this.logins.set(loginId, { verifier, nonce, expiresAt: now + LOGIN_LIFETIME });
    // The frontend may be on another origin in dev, so the login is tied by
    // the single-use loginId, PKCE and nonce rather than a cookie.
    sendJson(res, 200, { loginId, codeChallenge: s256(verifier), nonce });
  }

  // ─── 3. Complete a login ──────────────────────────────────────────────

  /** POST /api/v1/auth/super-app/complete  {"loginId", "code"} */
  async complete(req, res) {
    const body = await readJson(req);

    // Step 1. Take the started login OUT of the store (read and delete), so
    //   a loginId works once even if the rest fails.
    const loginId = String(body.loginId);
    const login = this.logins.get(loginId);
    this.logins.delete(loginId);
    const code = String(body.code ?? '');
    if (!login || nowSeconds() > login.expiresAt || !code) {
      return sendJson(res, 401, { error: 'login_restart' });
    }

    // Step 2. Redeem the code once at Gudea. Never retry with the same
    //   code: a second use counts as a replay and revokes the first.
    let tokens;
    try {
      const { token_endpoint: tokenEndpoint } = await this.gudea();
      const reply = await fetch(tokenEndpoint, {
        method: 'POST',
        body: new URLSearchParams({
          grant_type: 'authorization_code',
          code,
          code_verifier: login.verifier,
          client_id: this.clientId,
          client_assertion_type: 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer',
          client_assertion: await this.clientAssertion(tokenEndpoint),
        }),
        signal: AbortSignal.timeout(10_000),
      });
      if (reply.status !== 200) {
        console.warn(`[events] token endpoint said ${reply.status}`);
        return sendJson(res, 401, { error: 'login_restart' });
      }
      tokens = await reply.json();
    } catch (error) {
      console.warn(`[events] token endpoint unreachable: ${error.name}`);
      return sendJson(res, 401, { error: 'login_restart' });
    }

    // Step 3. Check the ID token (OIDC Core section 3.1.3.7).
    let claims;
    try {
      //   a. Gudea's signature, ES256 only; exp checked (60 s leeway).
      claims = await verifyEs256(String(tokens.id_token), this.gudeaKeys, { typ: 'JWT' });
      //   b. iss is exactly Gudea (item 2).
      if (claims.iss !== this.gudeaIssuer) throw new Error('iss');
      //   c. aud includes us; with more than one audience, azp is us (items 3-5).
      const aud = audiences(claims);
      if (!aud.includes(this.clientId)) throw new Error('aud');
      if (aud.length > 1 && claims.azp !== this.clientId) throw new Error('azp');
      //   d. nonce equals the one WE made for this login (item 11). This
      //      ties the token to this login and stops a replayed token.
      if (typeof claims.nonce !== 'string' || !safeEquals(claims.nonce, login.nonce)) {
        throw new Error('nonce');
      }
      //   e. A user id is there.
      if (typeof claims.sub !== 'string' || claims.sub === '') throw new Error('sub');
    } catch (error) {
      console.warn(`[events] SECURITY: ID token rejected (${error.message})`);
      return sendJson(res, 401, { error: 'login_failed' });
    }

    // Gudea's access token is only good for its userinfo endpoint, and the
    // ID token already has what we need: drop it. Never stored, never sent
    // to the frontend.
    delete tokens.access_token;

    // Step 4. Our own session. The user is identified by (issuer, sub).
    const user = { sub: claims.sub };
    for (const field of ['name', 'picture', 'phone_number']) {
      if (claims[field] !== undefined) user[field] = claims[field];
    }
    const session = randomToken();
    this.sessions.set(session, {
      user,
      sid: claims.sid ?? null, // Gudea's session id, for back-channel logout
      expiresAt: nowSeconds() + SESSION_LIFETIME,
    });
    sendJson(res, 200, { session, expiresIn: SESSION_LIFETIME, user });
  }

  /**
   * The client assertion for private_key_jwt (RFC 7523 section 3): a JWT
   * we sign, saying "I am this client", for Gudea's token endpoint only,
   * valid 60 seconds, with a fresh jti.
   */
  clientAssertion(tokenEndpoint) {
    const now = nowSeconds();
    return this.signer.sign({
      iss: this.clientId,
      sub: this.clientId,
      aud: tokenEndpoint,
      iat: now,
      exp: now + 60,
      jti: randomToken(16),
    });
  }

  // ─── Sessions and sign-out ────────────────────────────────────────────

  session(req) {
    const token = bearerToken(req);
    const s = token ? this.sessions.get(token) : undefined;
    return s && nowSeconds() <= s.expiresAt ? s : null;
  }

  /** GET /api/v1/me */
  me(req, res) {
    const s = this.session(req);
    if (!s) return sendJson(res, 401, { error: 'unauthenticated' });
    sendJson(res, 200, { user: s.user });
  }

  /** POST /api/v1/auth/logout: the user signs out of this mini app only. */
  logout(req, res) {
    const token = bearerToken(req);
    if (token) this.sessions.delete(token);
    sendEmpty(res, 204);
  }

  // ─── 4. Back-channel logout (OIDC Back-Channel Logout 1.0 section 2.6) ─

  /** POST /api/v1/auth/super-app/backchannel-logout  logout_token=<JWT> */
  async backchannelLogout(req, res) {
    if (!this.logoutLimit.allow(clientIp(req))) return tooManyRequests(res);
    const form = await readForm(req);
    try {
      await this.gudea();
      // a. Gudea's signature, ES256, header typ logout+jwt (section 2.4),
      //    so an ID token can never be passed off as a logout token.
      const c = await verifyEs256(form.logout_token ?? '', this.gudeaKeys, { typ: 'logout+jwt' });
      // b. From Gudea, for us.
      if (c.iss !== this.gudeaIssuer || !audiences(c).includes(this.clientId)) {
        throw new Error('iss/aud');
      }
      // c. Fresh: issued in the last 2 minutes.
      if (typeof c.iat !== 'number' || nowSeconds() - c.iat > 120) throw new Error('iat');
      // d. The logout event is there.
      const events = c.events;
      if (!events || typeof events !== 'object' ||
          !('http://schemas.openid.net/event/backchannel-logout' in events)) {
        throw new Error('events');
      }
      // e. A logout token never carries a nonce (section 2.4).
      if ('nonce' in c) throw new Error('nonce present');
      // f. Each logout token works once (jti).
      if (typeof c.jti !== 'string' || this.seenLogoutJtis.has(c.jti)) throw new Error('jti');
      this.seenLogoutJtis.add(c.jti);
      // g. End the sessions of that Gudea session (sid), or of that user.
      for (const [token, s] of this.sessions) {
        const match = c.sid ? s.sid === c.sid : s.user.sub === c.sub;
        if (match) this.sessions.delete(token);
      }
      sendEmpty(res, 200);
    } catch {
      sendJson(res, 400, { error: 'invalid_request' });
    }
  }

  // ─── Flow B: an API call carrying a Gudea access token ────────────────

  /** GET /api/v1/token-info  (Authorization: Bearer <Flow B access token>) */
  async tokenInfo(req, res) {
    const token = bearerToken(req);
    if (!token) return sendJson(res, 401, { error: 'invalid_token' });
    try {
      await this.gudea();
      // a. Gudea's signature, typ at+jwt (RFC 9068 section 4).
      const c = await verifyEs256(token, this.gudeaKeys, { typ: 'at+jwt' });
      // b. From Gudea, for THIS API (aud), issued to THIS mini app.
      if (c.iss !== this.gudeaIssuer) throw new Error('iss');
      if (!audiences(c).includes(this.publicUrl)) throw new Error('aud');
      if (c.client_id !== this.clientId) throw new Error('client_id');
      sendJson(res, 200, { sub: c.sub, scope: c.scope, expiresAt: c.exp });
    } catch {
      sendJson(res, 401, { error: 'invalid_token' });
    }
  }
}

/** Starts the backend on `port` (0 = any free port). This machine only. Resolves to the http.Server. */
export function serveEvents(backend, port, host = '127.0.0.1') {
  return new Promise((resolve) => {
    const httpServer = http.createServer(backend.handler);
    httpServer.listen(port, host, () => resolve(httpServer));
  });
}
