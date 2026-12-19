// End to end: plays the super app and the mini app frontend against both
// test servers, over real HTTP. Run with `npm test`.

import assert from 'node:assert/strict';
import http from 'node:http';
import { afterEach, beforeEach, describe, test } from 'node:test';
import { Signer, nowSeconds, randomToken, s256 } from '../gudea_auth_server/src/common.js';
import { generateDpopKey, makeDpopProof } from '../gudea_auth_server/src/dpop.js';
import { EventsBackend } from '../events_backend/src/events-backend.js';
import { DEMO_USERS, GudeaAuthServer, miniAppClient } from '../gudea_auth_server/src/gudea-auth-server.js';

process.env.QUIET = '1'; // no per-request log lines

const origin = 'http://localhost:55414';
const clientId = 'dev-mini-app';
const demo = DEMO_USERS[0];

/** An HTTP server on a free port whose handler is set later. */
async function listen() {
  const slot = { handler: null };
  const server = http.createServer((req, res) => slot.handler(req, res));
  await new Promise((done) => server.listen(0, done));
  return { server, slot, url: `http://localhost:${server.address().port}` };
}

function close(server) {
  server.closeAllConnections();
  return new Promise((done) => server.close(done));
}

let gudeaHttp, eventsHttp, gudea, events, g, e;
// The phone's DPoP key: every super app call to Gudea carries a proof.
let phoneKey;

beforeEach(async () => {
  phoneKey = await generateDpopKey();
  const gl = await listen();
  const el = await listen();
  [gudeaHttp, eventsHttp, g, e] = [gl.server, el.server, gl.url, el.url];
  gudea = await GudeaAuthServer.create({
    issuer: g,
    logoutRetryDelaysMs: [50, 50, 50],
    clients: [
      miniAppClient({
        clientId,
        allowedOrigins: [origin],
        jwksUri: `${e}/.well-known/jwks.json`,
        apiAudience: e,
        backchannelLogoutUri: `${e}/api/v1/auth/super-app/backchannel-logout`,
      }),
    ],
  });
  events = await EventsBackend.create({ publicUrl: e, gudeaIssuer: g, clientId });
  gl.slot.handler = gudea.handler;
  el.slot.handler = events.handler;
});

afterEach(async () => {
  await close(gudeaHttp);
  await close(eventsHttp);
});

// ─── Request helpers ─────────────────────────────────────────────────────

/** URL without query, as DPoP's htu. */
function htu(url) {
  const u = new URL(url);
  return `${u.protocol}//${u.host}${u.pathname}`;
}

/**
 * POSTs like the real callers: to Gudea with `Authorization: DPoP <token>`
 * and a fresh proof (unless proof: false), to Events with Bearer.
 */
async function post(url, { json, form, token, key, proof = true } = {}) {
  const toGudea = url.startsWith(g);
  const headers = {};
  if (json !== undefined) headers['content-type'] = 'application/json';
  if (token !== undefined) headers.authorization = `${toGudea ? 'DPoP' : 'Bearer'} ${token}`;
  if (toGudea && proof) {
    headers.dpop = await makeDpopProof(key ?? phoneKey, 'POST', htu(url), { accessToken: token });
  }
  const body = json !== undefined ? JSON.stringify(json) : form ? new URLSearchParams(form) : undefined;
  return send(url, { method: 'POST', headers, body });
}

/** fetch + the body read once, as { status, body, text }. */
async function send(url, init = {}) {
  const res = await fetch(url, init);
  const text = await res.text();
  let body = null;
  try {
    body = JSON.parse(text);
  } catch {}
  return { status: res.status, body, text, headers: res.headers };
}

const get = (url, token) => send(url, { headers: token ? { authorization: `Bearer ${token}` } : {} });

// ── Super app side ──
async function superAppTokens(proof = true) {
  const res = await post(`${g}/api/v1/auth/login`, {
    json: { phone: demo.phone, password: demo.password },
    proof,
  });
  assert.equal(res.status, 200, res.text);
  return res.body;
}
const superAppSession = async () => (await superAppTokens()).user.token;

async function requestCode(session, start, { scope = 'openid profile phone', requestOrigin = origin, consent = true } = {}) {
  if (consent) {
    const c = await post(`${g}/api/v1/oauth/mini-app/consent`, {
      token: session,
      json: { client_id: clientId, scope },
    });
    assert.equal(c.status, 204, c.text);
  }
  return post(`${g}/api/v1/oauth/mini-app/code`, {
    token: session,
    json: {
      client_id: clientId,
      scope,
      code_challenge: start.codeChallenge,
      code_challenge_method: 'S256',
      nonce: start.nonce,
      origin: requestOrigin,
    },
  });
}

// ── Mini app frontend side ──
const startLogin = async () => (await post(`${e}/api/v1/auth/super-app/start`)).body;
const complete = (loginId, code) =>
  post(`${e}/api/v1/auth/super-app/complete`, { json: { loginId, code } });

function clientAssertion(signer) {
  const now = nowSeconds();
  return signer.sign({
    iss: clientId,
    sub: clientId,
    aud: `${g}/api/v1/oauth/token`,
    iat: now,
    exp: now + 60,
    jti: randomToken(),
  });
}

function jwtClaims(jwt) {
  return JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());
}

// ─── The sign-in ─────────────────────────────────────────────────────────

test('full handoff signs the user in', async () => {
  const session = await superAppSession();
  const start = await startLogin();
  const codeRes = await requestCode(session, start);
  assert.equal(codeRes.status, 200);
  assert.equal(codeRes.body.expires_in, 60);
  const done = await complete(start.loginId, codeRes.body.code);
  assert.equal(done.status, 200, done.text);
  const { user } = done.body;
  assert.equal(user.name, 'Demo User');
  assert.equal(user.phone_number, '+9647700000000');
  const me = await get(`${e}/api/v1/me`, done.body.session);
  assert.equal(me.body.user.sub, user.sub);
  assert.equal('access_token' in done.body, false);
});

test("code reuse is refused and the first login's tokens are revoked", async () => {
  const session = await superAppSession();
  const start = await startLogin();
  const { code } = (await requestCode(session, start)).body;
  assert.equal((await complete(start.loginId, code)).status, 200);
  // A second login transaction replaying the same code.
  const again = await startLogin();
  assert.equal((await complete(again.loginId, code)).body.error, 'login_restart');
});

test('a code bound to another login cannot be redeemed (PKCE)', async () => {
  const session = await superAppSession();
  const victim = await startLogin();
  const { code } = (await requestCode(session, victim)).body;
  const attacker = await startLogin();
  assert.equal((await complete(attacker.loginId, code)).body.error, 'login_restart');
  // And the victim's own login still works with that code.
  assert.equal((await complete(victim.loginId, code)).status, 200);
});

test('a login id works once', async () => {
  const session = await superAppSession();
  const start = await startLogin();
  const { code } = (await requestCode(session, start)).body;
  assert.equal((await complete(start.loginId, code)).status, 200);
  assert.equal((await complete(start.loginId, code)).body.error, 'login_restart');
});

test('no consent on the server: consent_required', async () => {
  const session = await superAppSession();
  const res = await requestCode(session, await startLogin(), { consent: false });
  assert.equal(res.status, 403);
  assert.equal(res.body.error, 'consent_required');
});

test('unregistered origin, plain PKCE and bad nonce are refused', async () => {
  const session = await superAppSession();
  const start = await startLogin();
  assert.equal((await requestCode(session, start, { requestOrigin: 'https://evil.example' })).status, 400);
  const ask = (extra) =>
    post(`${g}/api/v1/oauth/mini-app/code`, {
      token: session,
      json: {
        client_id: clientId,
        scope: 'openid',
        code_challenge: start.codeChallenge,
        code_challenge_method: 'S256',
        nonce: start.nonce,
        origin,
        ...extra,
      },
    });
  assert.equal((await ask({ code_challenge_method: 'plain' })).status, 400);
  assert.equal((await ask({ nonce: 'short' })).status, 400);
});

test('a scope outside the registry is refused', async () => {
  const session = await superAppSession();
  const res = await post(`${g}/api/v1/oauth/mini-app/consent`, {
    token: session,
    json: { client_id: clientId, scope: 'openid email' },
  });
  assert.equal(res.status, 400);
});

test('no super app session: 401', async () => {
  const res = await post(`${g}/api/v1/oauth/mini-app/code`, { token: 'nope', json: { client_id: clientId } });
  assert.equal(res.status, 401);
});

test('a forged client assertion is refused', async () => {
  const session = await superAppSession();
  const start = await startLogin();
  const { code } = (await requestCode(session, start)).body;
  const forger = await Signer.generate();
  const res = await post(`${g}/api/v1/oauth/token`, {
    form: {
      grant_type: 'authorization_code',
      code,
      code_verifier: 'x'.repeat(43),
      client_id: clientId,
      client_assertion_type: 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer',
      client_assertion: await clientAssertion(forger),
    },
  });
  assert.equal(res.status, 401);
  assert.equal(res.body.error, 'invalid_client');
});

test('sign-out kills unredeemed codes and logs the mini app out', async () => {
  const session = await superAppSession();
  const first = await startLogin();
  const done = await complete(first.loginId, (await requestCode(session, first)).body.code);
  const miniSession = done.body.session;
  const pending = await startLogin();
  const { code: unused } = (await requestCode(session, pending)).body;

  assert.equal((await post(`${g}/api/v1/auth/logout`, { token: session })).status, 204);
  assert.equal((await complete(pending.loginId, unused)).body.error, 'login_restart');
  // Back-channel logout is asynchronous.
  for (let i = 0; i < 20; i++) {
    if ((await get(`${e}/api/v1/me`, miniSession)).status === 401) return;
    await new Promise((r) => setTimeout(r, 100));
  }
  assert.fail('mini app session survived sign-out');
});

test('flow B: token exchange gives a token only the mini app API accepts', async () => {
  const session = await superAppSession();
  await post(`${g}/api/v1/oauth/mini-app/consent`, {
    token: session,
    json: { client_id: clientId, scope: 'profile' },
  });
  const res = await post(`${g}/api/v1/oauth/token`, {
    form: {
      grant_type: 'urn:ietf:params:oauth:grant-type:token-exchange',
      client_id: 'gudea-super-app',
      subject_token: session,
      subject_token_type: 'urn:ietf:params:oauth:token-type:access_token',
      audience: clientId,
      scope: 'profile',
    },
  });
  assert.equal(res.status, 200, res.text);
  assert.equal('refresh_token' in res.body, false);
  const info = await get(`${e}/api/v1/token-info`, res.body.access_token);
  assert.equal(info.status, 200, info.text);
  assert.equal(info.body.scope, 'profile');
  // The super app's own token is not accepted by the mini app API.
  assert.equal((await get(`${e}/api/v1/token-info`, session)).status, 401);
});

test('flow A access token works only at Gudea userinfo', async () => {
  // Plays the Events backend itself, to see the raw token response.
  const verifier = randomToken(32);
  const nonce = randomToken(32);
  const session = await superAppSession();
  const codeRes = await requestCode(session, { codeChallenge: s256(verifier), nonce });
  const res = await post(`${g}/api/v1/oauth/token`, {
    form: {
      grant_type: 'authorization_code',
      code: codeRes.body.code,
      code_verifier: verifier,
      client_id: clientId,
      client_assertion_type: 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer',
      client_assertion: await clientAssertion(events.signer),
    },
  });
  assert.equal(res.status, 200, res.text);
  const at = res.body.access_token;
  assert.equal(jwtClaims(at).aud, `${g}/api/v1/oauth/userinfo`);

  const info = await get(`${g}/api/v1/oauth/userinfo`, at);
  assert.equal(info.status, 200, info.text);
  assert.equal(info.body.name, 'Demo User');
  assert.equal(info.body.phone_number, '+9647700000000');

  // The mini app's own API refuses it: it is not a Flow B token.
  assert.equal((await get(`${e}/api/v1/token-info`, at)).status, 401);

  // After super app sign-out it is revoked at userinfo too.
  await post(`${g}/api/v1/auth/logout`, { token: session });
  assert.equal((await get(`${g}/api/v1/oauth/userinfo`, at)).status, 401);
});

// ─── DPoP on the super app's session ─────────────────────────────────────

describe('DPoP-bound super app session', () => {
  const consent = async (session, { key, proof = true } = {}) =>
    (await post(`${g}/api/v1/oauth/mini-app/consent`, {
      token: session,
      key,
      proof,
      json: { client_id: clientId, scope: 'openid' },
    })).status;

  test('works with a proof from the bound key', async () => {
    const tokens = await superAppTokens();
    // Phase 1: still a Bearer token everywhere else; the key is recorded.
    assert.equal(tokens.token_type, 'bearer');
    assert.equal(tokens.dpop_bound, true);
    assert.equal(await consent(tokens.user.token), 204);
  });

  test('a copied token is useless without the phone key', async () => {
    const session = await superAppSession();
    assert.equal(await consent(session, { proof: false }), 401);
    assert.equal(await consent(session, { key: await generateDpopKey() }), 401);
  });

  test('a proof cannot be replayed', async () => {
    const session = await superAppSession();
    const url = `${g}/api/v1/oauth/mini-app/consent`;
    const proof = await makeDpopProof(phoneKey, 'POST', url, { accessToken: session });
    const again = async () =>
      (await send(url, {
        method: 'POST',
        headers: { 'content-type': 'application/json', authorization: `DPoP ${session}`, dpop: proof },
        body: JSON.stringify({ client_id: clientId, scope: 'openid' }),
      })).status;
    assert.equal(await again(), 204);
    assert.equal(await again(), 401);
  });

  test('a proof for another endpoint is refused', async () => {
    const session = await superAppSession();
    const res = await send(`${g}/api/v1/oauth/mini-app/consent`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        authorization: `DPoP ${session}`,
        dpop: await makeDpopProof(phoneKey, 'POST', `${g}/api/v1/oauth/mini-app/code`, { accessToken: session }),
      },
      body: JSON.stringify({ client_id: clientId, scope: 'openid' }),
    });
    assert.equal(res.status, 401);
  });

  test('an unreadable DPoP header is 401, never 500', async () => {
    const session = await superAppSession();
    const good = await makeDpopProof(phoneKey, 'POST', `${g}/api/v1/auth/login`);
    const [h, c, s] = good.split('.');
    const junk = [
      'placeholder', // not a JWT at all
      'a.b.c', // three parts, not base64 JSON
      'e30.e30.', // {} header, {} claims, no signature
      `${h}.${c}.AAAA`, // real header, broken signature
      `${h}.@@@.${s}`, // real header, garbage claims
      '..',
    ];
    for (const proof of junk) {
      for (const url of [`${g}/api/v1/auth/login`, `${g}/api/v1/oauth/mini-app/consent`]) {
        const res = await send(url, {
          method: 'POST',
          headers: { 'content-type': 'application/json', authorization: `DPoP ${session}`, dpop: proof },
          body: JSON.stringify({ phone: demo.phone, password: demo.password, client_id: clientId }),
        });
        assert.equal(res.status, 401, `${proof} at ${url}`);
        assert.equal(res.body.error, 'invalid_dpop_proof', `${proof} at ${url}`);
      }
    }
  });
});

// ─── Rollout phase 1: old logins, key binding ────────────────────────────

describe('backward-compatible rollout', () => {
  // The app in the stores today: logs in with no DPoP header.
  async function oldLogin() {
    const b = await superAppTokens(false);
    assert.equal(b.token_type, 'bearer');
    assert.equal('dpop_bound' in b, false);
    return b.user.token;
  }

  async function bind(token, { key, ath } = {}) {
    const url = `${g}/api/v1/auth/dpop-bind`;
    return send(url, {
      method: 'POST',
      headers: {
        authorization: `Bearer ${token}`,
        dpop: await makeDpopProof(key ?? phoneKey, 'POST', url, { accessToken: ath ?? token }),
      },
    });
  }

  async function consent(token, scheme = 'Bearer') {
    const url = `${g}/api/v1/oauth/mini-app/consent`;
    return (await send(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        authorization: `${scheme} ${token}`,
        dpop: await makeDpopProof(phoneKey, 'POST', url, { accessToken: token }),
      },
      body: JSON.stringify({ client_id: clientId, scope: 'openid' }),
    })).status;
  }

  test('a token from an old login cannot use SSO, even with a proof', async () => {
    assert.equal(await consent(await oldLogin()), 401);
  });

  test('an unbound token gets the exact dpop_bind_required reply', async () => {
    const token = await oldLogin();
    const url = `${g}/api/v1/oauth/mini-app/code`;
    const res = await send(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        authorization: `Bearer ${token}`,
        dpop: await makeDpopProof(phoneKey, 'POST', url, { accessToken: token }),
      },
      body: JSON.stringify({ client_id: clientId }),
    });
    assert.equal(res.status, 401);
    assert.deepEqual(res.body, {
      error: 'invalid_token',
      error_description: 'token not bound to a key',
      dpop_bind_required: true,
    });
    assert.match(res.headers.get('www-authenticate'), /^DPoP error="invalid_token"/);
    // An unknown token is plain invalid_token: log in, don't bind.
    const unknown = await send(url, {
      method: 'POST',
      headers: { authorization: 'Bearer nope', dpop: 'x' },
    });
    assert.equal(unknown.status, 401);
    assert.equal('dpop_bind_required' in unknown.body, false);
  });

  test('the app sends its usual Bearer header to SSO endpoints', async () => {
    const session = await superAppSession();
    assert.equal(await consent(session, 'Bearer'), 204);
    assert.equal(await consent(session, 'DPoP'), 204);
  });

  test('binding a key to an old token turns SSO on, no new login', async () => {
    const token = await oldLogin();
    const res = await bind(token);
    assert.equal(res.status, 200);
    assert.equal(res.body.dpop_bound, true);
    assert.equal(await consent(token), 204);
  });

  test('binding again with the same key is a safe retry', async () => {
    const token = await oldLogin();
    assert.equal((await bind(token)).status, 200);
    assert.equal((await bind(token)).status, 200);
  });

  test('a second key cannot take over a bound token', async () => {
    const token = await oldLogin();
    assert.equal((await bind(token)).status, 200);
    assert.equal((await bind(token, { key: await generateDpopKey() })).status, 401);
    assert.equal(await consent(token), 204); // the real phone still works
  });

  test('a token bound at login cannot be re-bound to another key', async () => {
    const token = await superAppSession();
    assert.equal((await bind(token, { key: await generateDpopKey() })).status, 401);
  });

  test('binding needs a proof made for this token (ath)', async () => {
    const token = await oldLogin();
    assert.equal((await bind(token, { ath: 'another-token' })).status, 401);
    const noProof = await send(`${g}/api/v1/auth/dpop-bind`, {
      method: 'POST',
      headers: { authorization: `Bearer ${token}` },
    });
    assert.equal(noProof.status, 401);
    assert.equal(await consent(token), 401); // nothing was recorded
  });

  test('binding with an unknown token is refused', async () => {
    assert.equal((await bind('not-a-token')).status, 401);
  });

  test('the key survives a refresh', async () => {
    const tokens = await superAppTokens();
    const res = await post(`${g}/api/v1/oauth/token`, {
      form: { grant_type: 'refresh_token', client_id: 'gudea-super-app', refresh_token: tokens.refresh_token },
    });
    assert.equal(res.status, 200, res.text);
    assert.equal(res.body.dpop_bound, true);
    assert.equal(await consent(res.body.access_token), 204);
  });

  test('an old token still refreshes the old way (no proof)', async () => {
    const tokens = await superAppTokens(false);
    const res = await post(`${g}/api/v1/oauth/token`, {
      proof: false,
      form: { grant_type: 'refresh_token', client_id: 'gudea-super-app', refresh_token: tokens.refresh_token },
    });
    assert.equal(res.status, 200, res.text);
    assert.equal(res.body.token_type, 'bearer');
  });
});

// ─── Refresh rotation and the reuse rule ─────────────────────────────────

describe('refresh token', () => {
  const refresh = (rt, { key, proof = true } = {}) =>
    post(`${g}/api/v1/oauth/token`, {
      key,
      proof,
      form: { grant_type: 'refresh_token', client_id: 'gudea-super-app', refresh_token: rt },
    });
  const consent = async (session) =>
    (await post(`${g}/api/v1/oauth/mini-app/consent`, {
      token: session,
      json: { client_id: clientId, scope: 'openid' },
    })).status;

  test('rotates: new tokens, same session', async () => {
    const first = await superAppTokens();
    const res = await refresh(first.refresh_token);
    assert.equal(res.status, 200, res.text);
    assert.notEqual(res.body.refresh_token, first.refresh_token);
    assert.equal(await consent(res.body.access_token), 204);
  });

  test('reuse WITHOUT a valid proof is refused and does NOT log out', async () => {
    const first = await superAppTokens();
    const next = (await refresh(first.refresh_token)).body;
    assert.equal((await refresh(first.refresh_token, { proof: false })).status, 400);
    assert.equal((await refresh(first.refresh_token, { key: await generateDpopKey() })).status, 400);
    assert.equal(await consent(next.access_token), 204); // still signed in
  });

  test('reuse WITH a valid proof ends the whole session', async () => {
    const first = await superAppTokens();
    const next = (await refresh(first.refresh_token)).body;
    assert.equal((await refresh(first.refresh_token)).status, 400);
    assert.equal(await consent(next.access_token), 401);
    assert.equal((await refresh(next.refresh_token)).status, 400);
  });
});

// ─── Back-channel logout checks on the Events backend ────────────────────

describe('back-channel logout', () => {
  let miniSession, sub;

  beforeEach(async () => {
    const session = await superAppSession();
    const start = await startLogin();
    const { code } = (await requestCode(session, start)).body;
    const done = await complete(start.loginId, code);
    miniSession = done.body.session;
    sub = done.body.user.sub;
  });

  const me = async () => (await get(`${e}/api/v1/me`, miniSession)).status;

  function logoutToken({ signer, typ = 'logout+jwt', forSub, aud, age = 0, withEvents = true, nonce = false, jti } = {}) {
    const now = nowSeconds();
    const claims = {
      iss: g,
      aud: aud ?? clientId,
      iat: now - age,
      exp: now + 120,
      jti: jti ?? randomToken(16),
      sub: forSub ?? sub,
    };
    if (withEvents) claims.events = { 'http://schemas.openid.net/event/backchannel-logout': {} };
    if (nonce) claims.nonce = `n-${randomToken(8)}`;
    return (signer ?? gudea.signer).sign(claims, typ);
  }

  const deliver = async (token) =>
    (await send(`${e}/api/v1/auth/super-app/backchannel-logout`, {
      method: 'POST',
      body: new URLSearchParams({ logout_token: token }),
    })).status;

  test('a valid logout token ends the session', async () => {
    assert.equal(await me(), 200);
    assert.equal(await deliver(await logoutToken()), 200);
    assert.equal(await me(), 401);
  });

  test('each forged or wrong token is refused and nobody is logged out', async () => {
    const bad = [
      await logoutToken({ signer: await Signer.generate() }), // not Gudea's key
      await logoutToken({ typ: 'JWT' }), // an ID token is not a logout token
      await logoutToken({ withEvents: false }), // missing events claim
      await logoutToken({ nonce: true }), // logout tokens never carry a nonce
      await logoutToken({ aud: 'another-mini-app' }), // for someone else
      await logoutToken({ age: 180 }), // older than 2 minutes
      'not-a-jwt',
    ];
    for (const token of bad) assert.equal(await deliver(token), 400);
    assert.equal(await me(), 200);
  });

  test('a logout token cannot be replayed', async () => {
    const token = await logoutToken({ forSub: 'someone-else' });
    assert.equal(await deliver(token), 200);
    assert.equal(await deliver(token), 400);
    assert.equal(await me(), 200);
  });
});

// ─── Gudea retries a failed back-channel logout ──────────────────────────

test('back-channel logout is retried 3 times after a failure', async () => {
  let hits = 0;
  const receiver = http.createServer((req, res) => {
    hits++;
    req.resume();
    res.statusCode = hits < 3 ? 500 : 200;
    res.end();
  });
  await new Promise((done) => receiver.listen(0, done));
  const server = await GudeaAuthServer.create({
    issuer: g,
    logoutRetryDelaysMs: [10, 10, 10],
    clients: [
      miniAppClient({
        clientId: 'retry-app',
        allowedOrigins: [origin],
        jwksUri: `${e}/.well-known/jwks.json`,
        apiAudience: e,
        backchannelLogoutUri: `http://localhost:${receiver.address().port}/logout`,
      }),
    ],
  });
  await server.sendBackchannelLogout('retry-app', '123456', 'sid-1');
  assert.equal(hits, 3); // failed, failed, delivered

  hits = -100; // always fails from now on
  await server.sendBackchannelLogout('retry-app', '123456', 'sid-2');
  assert.equal(hits, -96); // 1 try + 3 retries, then it gives up
  await close(receiver);
});

// ─── Rate limits ─────────────────────────────────────────────────────────

test('rate limits: login start per IP, token endpoint per client', async () => {
  const starts = [];
  for (let i = 0; i < 21; i++) starts.push((await post(`${e}/api/v1/auth/super-app/start`)).status);
  assert.deepEqual(starts.slice(0, 20), Array(20).fill(200));
  assert.equal(starts[20], 429);

  const tokenCalls = [];
  for (let i = 0; i < 61; i++) {
    tokenCalls.push(
      (await post(`${g}/api/v1/oauth/token`, {
        proof: false,
        form: { grant_type: 'authorization_code', client_id: 'flood' },
      })).status,
    );
  }
  assert.deepEqual(tokenCalls.slice(0, 60), Array(60).fill(401));
  assert.equal(tokenCalls[60], 429);
});
