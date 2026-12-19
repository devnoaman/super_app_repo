// The Events backend on its own, started like `npm start`. The whole
// handoff with Gudea is in ../../e2e.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { startServer } from './start.js';

let server;
// Gudea is not running: the endpoints below never need it.
before(async () => (server = await startServer(['--gudea-issuer', 'http://localhost:1'])));
after(() => server.stop());

test('publishes its public key for client assertions', async () => {
  const jwks = await (await fetch(`${server.url}/.well-known/jwks.json`)).json();
  assert.equal(jwks.keys.length, 1);
  assert.equal(jwks.keys[0].d, undefined, 'never the private part');
});

test('start: a login id, a PKCE challenge and a nonce, never the verifier', async () => {
  const res = await fetch(`${server.url}/api/v1/auth/super-app/start`, {
    method: 'POST',
    headers: { origin: 'http://localhost:55414' },
  });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.match(body.loginId, /^lg_/);
  assert.match(body.codeChallenge, /^[A-Za-z0-9_-]{43}$/);
  assert.ok(body.nonce);
  assert.equal(body.verifier, undefined);
});

test('me without a session is 401', async () => {
  const res = await fetch(`${server.url}/api/v1/me`);
  assert.equal(res.status, 401);
});
