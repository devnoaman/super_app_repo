// The adapter against a stand-in for ZainCash. It checks our side of the
// contract; only `npm run check:zaincash` talks to the real one.

import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import http from 'node:http';
import { afterEach, beforeEach, test } from 'node:test';
import { GatewayRefused } from '../src/gateway-errors.js';
import { ZainCashGateway } from '../src/zaincash-gateway.js';

const credentials = { clientId: 'cid', clientSecret: 'secret' };
const init = { reference: 'ref-1', amount: 1000, currency: 'IQD', credentials, returnUrl: 'https://shop.example/back' };
let server, gateway, seen, answers, clock;

beforeEach(async () => {
  seen = [];
  clock = 1_800_000_000_000;
  answers = { '/oauth2/token': () => [200, { access_token: 'tok', expires_in: 600 }] };
  server = http.createServer(async (req, res) => {
    let body = '';
    for await (const chunk of req) body += chunk;
    const path = req.url.replace('/api/v2/payment-gateway/transaction', '');
    const json = req.headers['content-type'] === 'application/json' ? JSON.parse(body) : body;
    seen.push({ method: req.method, path, json, auth: req.headers.authorization });
    const [status, answer] = answers[path]?.(json) ?? [404, {}];
    res.writeHead(status, { 'content-type': 'application/json' });
    res.end(JSON.stringify(answer));
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  gateway = new ZainCashGateway({ baseUrl: `http://127.0.0.1:${server.address().port}`, now: () => clock });
});
afterEach(() => new Promise((done) => { server.closeAllConnections(); server.close(done); }));

const tx = { transactionId: 't-1', amount: { value: '1000', currency: 'IQD' } };

test('start and inquire read both response shapes', async () => {
  for (const wrap of [(d) => ({ transactionDetails: d }), (d) => d]) {
    answers['/init'] = () => [200, { ...wrap(tx), redirectUrl: 'https://pg.example/pay' }];
    answers['/inquiry/t-1'] = () => [200, { ...wrap(tx), status: 'SUCCESS' }];
    assert.deepEqual(await gateway.start(init), { redirectUrl: 'https://pg.example/pay', gatewayId: 't-1' });
    assert.deepEqual(await gateway.inquire({ gatewayId: 't-1', credentials }), { status: 'paid', amount: 1000, currency: 'IQD' });
  }
  const sent = seen.find((r) => r.path === '/init');
  assert.equal(sent.auth, 'Bearer tok');
  assert.deepEqual(sent.json.amount, { value: '1000', currency: 'IQD' });
  assert.equal(sent.json.externalReferenceId, 'ref-1');
  assert.equal(seen.filter((r) => r.path === '/oauth2/token').length, 1);
});

test('statuses: unknown is pending, a missing amount never matches', async () => {
  const ask = async (raw) => {
    answers['/inquiry/t-1'] = () => [200, raw];
    return gateway.inquire({ gatewayId: 't-1', credentials });
  };
  for (const [raw, ours] of [['OTP_SENT', 'pending'], ['NEW_ONE', 'pending'], ['EXPIRED', 'failed'], ['FAILED', 'failed']]) {
    assert.equal((await ask({ ...tx, status: raw })).status, ours);
  }
  assert.ok(Number.isNaN((await ask({ status: 'SUCCESS' })).amount));
});

test('an expired token is renewed once', async () => {
  let calls = 0;
  answers['/init'] = () => (++calls === 1 ? [401, {}] : [200, { ...tx, redirectUrl: 'https://pg.example/pay' }]);
  await gateway.start(init);
  assert.equal(calls, 2);
});

test('refused and lost answers differ', async () => {
  answers['/init'] = () => [400, { code: 'PGW-063', message: 'Invalid Amount' }];
  await assert.rejects(gateway.start(init), GatewayRefused);
  answers['/init'] = () => [502, {}];
  await assert.rejects(gateway.start(init), (e) => !(e instanceof GatewayRefused));
});

const refund = (extra) => gateway.refund({ gatewayId: 't-1', amount: 1000, total: 1000, refundedBefore: 0, idempotencyKey: 'ref_1', firstTriedAt: clock, lastTriedAt: null, credentials, ...extra });
const posts = () => seen.filter((r) => /reverse$/.test(r.path));

test('full and partial refunds use their own calls', async () => {
  answers['/reverse'] = answers['/partial-reverse'] = () => [200, { status: 'COMPLETED' }];
  await refund();
  await refund({ amount: 400 });
  await refund({ amount: 600, refundedBefore: 400 });
  assert.deepEqual(posts().map((r) => [r.path, r.json.amount]), [['/reverse', undefined], ['/partial-reverse', '400'], ['/partial-reverse', '600']]);
  assert.equal(posts()[0].json.reason, 'ref_1');
});

test('a refund refused with HTTP 200 is refused', async () => {
  answers['/reverse'] = () => [200, { status: 'FAILED', errorMessage: 'no' }];
  await assert.rejects(refund(), GatewayRefused);
});

test('a refusal on a retry stays open for a person', async () => {
  const again = { firstTriedAt: clock, lastTriedAt: clock };
  clock += 121_000;
  answers['/reversals'] = () => [200, []];
  for (const answer of [[200, { status: 'FAILED', errorMessage: 'already reversed' }], [400, { code: 'PGW-043' }]]) {
    answers['/reverse'] = () => answer;
    await assert.rejects(refund(again), (e) => !(e instanceof GatewayRefused) && /by hand/.test(e.message));
  }
  answers['/reversals'] = () => [403, {}];
  await assert.rejects(refund(again), (e) => !(e instanceof GatewayRefused));
});

test('a retried refund looks first and never pays twice', async () => {
  const firstTriedAt = clock;
  const retry = () => refund({ firstTriedAt, lastTriedAt: firstTriedAt });
  answers['/reverse'] = () => [200, { status: 'COMPLETED' }];
  await assert.rejects(retry(), /moments ago/);
  clock += 121_000;
  await assert.rejects(retry()); // the list can't be read: don't guess
  const others = Array.from({ length: 100 }, () => ({ reason: 'x', status: 'COMPLETED' }));
  answers['/reversals'] = ({ page }) => [200, page === 0 ? others : [{ reason: 'ref_1', status: 'COMPLETED' }]];
  await retry();
  assert.equal(posts().length, 0);
  assert.equal(seen.find((r) => r.path === '/reversals').method, 'GET');
  answers['/reversals'] = () => [200, [{ reason: 'ref_1', status: 'PENDING' }]];
  await assert.rejects(retry(), /still pending/);
  answers['/reversals'] = () => [200, []];
  await retry();
  assert.equal(posts().length, 1);
});

test('webhooks need a valid HS256 signature', () => {
  const part = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const token = (alg, key) => {
    const text = `${part({ alg })}.${part({ data: { merchantReferenceId: 'ref-1' } })}`;
    return JSON.stringify({ webhook_token: `${text}.${createHmac('sha256', key).update(text).digest('base64url')}` });
  };
  const verify = (body, apiKey = 'key') => () => gateway.verifyWebhook(body, {}, { apiKey });
  assert.equal(gateway.webhookReference(token('HS256', 'key')), 'ref-1');
  verify(token('HS256', 'key'))();
  verify(token('HS256', 'other'), 'other')(); // another shop's account
  assert.throws(verify(token('HS256', 'other')), /bad signature/);
  assert.throws(verify(token('none', 'key')), /bad algorithm/);
  assert.throws(verify(token('HS256', ''), ''), /no apiKey/);
});

test('only whole dinars', () => {
  assert.equal(gateway.supports({ currency: 'IQD', decimals: 0 }), true);
  assert.equal(gateway.supports({ currency: 'IQD', decimals: 3 }), false);
  assert.equal(gateway.supports({ currency: 'USD', decimals: 2 }), false);
});
