// The Gudea auth server on its own, started like `npm start`. The whole
// handoff with a mini app backend is in ../../e2e.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { generateDpopKey, makeDpopProof } from '../src/dpop.js';
import { DEMO_USERS } from '../src/gudea-auth-server.js';
import { startServer } from './start.js';

let server;
before(async () => (server = await startServer()));
after(() => server.stop());

const demo = DEMO_USERS[0];

async function post(path, { json, token, proof } = {}) {
  const headers = { 'content-type': 'application/json' };
  if (token) headers.authorization = `DPoP ${token}`;
  if (proof) headers.dpop = proof;
  const res = await fetch(`${server.url}${path}`, {
    method: 'POST',
    headers,
    body: JSON.stringify(json ?? {}),
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : {}, headers: res.headers };
}

const proofFor = (key, path, accessToken) =>
  makeDpopProof(key, 'POST', `${server.url}${path}`, { accessToken });

test('discovery names this issuer and the /api/v1 endpoints', async () => {
  const d = await (await fetch(`${server.url}/.well-known/openid-configuration`)).json();
  assert.equal(d.issuer, server.url);
  assert.equal(d.token_endpoint, `${server.url}/api/v1/oauth/token`);
});

test('login without DPoP: an old app, an unbound token', async () => {
  const r = await post('/api/v1/auth/login', { json: { phone: demo.phone, password: demo.password } });
  assert.equal(r.status, 200);
  assert.equal(r.body.token_type, 'bearer');
  assert.ok(r.body.user.token);
  assert.equal(r.body.dpop_bound, undefined);
});

test('login with a proof binds the token to the key', async () => {
  const key = await generateDpopKey();
  const r = await post('/api/v1/auth/login', {
    json: { phone: demo.phone, password: demo.password },
    proof: await proofFor(key, '/api/v1/auth/login'),
  });
  assert.equal(r.status, 200);
  assert.equal(r.body.dpop_bound, true);
});

test('wrong password is 401 invalid_credentials', async () => {
  const r = await post('/api/v1/auth/login', { json: { phone: demo.phone, password: 'nope' } });
  assert.equal(r.status, 401);
  assert.equal(r.body.error, 'invalid_credentials');
});

test('an unbound token gets dpop_bind_required; dpop-bind fixes it', async () => {
  const key = await generateDpopKey();
  const login = await post('/api/v1/auth/login', { json: { phone: demo.phone, password: demo.password } });
  const token = login.body.user.token;
  const consent = '/api/v1/oauth/mini-app/consent';
  const json = { client_id: 'dev-mini-app', scope: 'openid profile' };

  const refused = await post(consent, { json, token, proof: await proofFor(key, consent, token) });
  assert.equal(refused.status, 401);
  assert.equal(refused.body.dpop_bind_required, true);

  const bind = await fetch(`${server.url}/api/v1/auth/dpop-bind`, {
    method: 'POST',
    headers: {
      authorization: `Bearer ${token}`,
      dpop: await proofFor(key, '/api/v1/auth/dpop-bind', token),
    },
  });
  assert.equal(bind.status, 200);

  const ok = await post(consent, { json, token, proof: await proofFor(key, consent, token) });
  assert.equal(ok.status, 204);
});
