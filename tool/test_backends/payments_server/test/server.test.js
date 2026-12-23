import assert from 'node:assert/strict';
import http from 'node:http';
import { afterEach, beforeEach, describe, test } from 'node:test';
import { FakeGateway } from '../src/fake-gateway.js';
import { GatewayRefused } from '../src/gateway-errors.js';
import { demoShopHandler } from '../src/demo-shop.js';
import { Payments, signEvent, verifyEvent } from '../src/payments.js';
import { paymentsHandler } from '../src/server.js';

let server, url, payments, gateway, other, clock, sent, sendFails;

beforeEach(async () => {
  let handler;
  server = http.createServer((req, res) => handler(req, res));
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  url = `http://127.0.0.1:${server.address().port}`;
  clock = 1_800_000_000_000;
  sent = [];
  sendFails = false;
  gateway = new FakeGateway({ publicUrl: url });
  other = new FakeGateway({ id: 'other', label: 'Other', publicUrl: url });
  payments = new Payments({
    gateways: [gateway, other],
    returnUrl: `${url}/v1/return`,
    now: () => clock,
    send: async (to, headers, body) => {
      if (sendFails) throw new Error('down');
      sent.push({ to, headers, body });
    },
    platform: { name: 'Super App', accounts: { fake: { accountId: 'platform' }, other: { accountId: 'platform' } } },
    merchants: [
      { miniAppId: 'direct', payeeName: 'Direct Shop', apiKey: 'key-for-direct-shop', webhookUrl: 'https://d.example', webhookSecret: 'secret-one-000000', settlement: 'direct', feeBps: 250, accounts: { fake: { accountId: 'direct' } } },
      { miniAppId: 'platform', payeeName: 'Platform Shop', apiKey: 'key-for-platform-shop', webhookUrl: 'https://p.example', webhookSecret: 'secret-two-000000', settlement: 'platform', feeBps: 250 },
    ],
  });
  handler = paymentsHandler({
    payments, fakeGateway: gateway,
    authenticateUser: (req) => /^Bearer user:(\w+)$/.exec(req.headers.authorization ?? '')?.[1] ?? null,
  });
});

afterEach(() => {
  server.closeAllConnections();
  return new Promise((done) => server.close(done));
});

async function call(method, path, { as, key, json, headers = {} } = {}) {
  const res = await fetch(url + path, {
    method,
    headers: { ...(as && { authorization: `Bearer ${as}` }), ...(key && { 'idempotency-key': key }), ...headers },
    body: json === undefined ? undefined : JSON.stringify(json),
  });
  return { status: res.status, body: await res.json() };
}

const input = { amount: 10_001, currency: 'IQD', decimals: 0, orderRef: 'A-1', userId: 'u1', description: 'Two shirts' };
const create = async (app = 'direct', key = 'c1', extra = {}) =>
  (await call('POST', '/v1/payments', { as: `key-for-${app}-shop`, key, json: { ...input, ...extra } })).body.id;
const start = (id, method = 'fake', as = 'user:u1') => call('POST', `/v1/app/payments/${id}/attempts`, { as, json: { method } });
const refOf = (id) => payments.orders.get(id).attempt.reference;
async function pay(id) {
  await start(id);
  gateway.decide(refOf(id), 'paid');
  await payments.settle(refOf(id));
}
const ledger = (app) => ({
  toMerchant: payments.ledger.owedToMerchant(app, 'IQD'),
  byMerchant: payments.ledger.owedByMerchant(app, 'IQD'),
  fees: -payments.ledger.balance('revenue:fees', 'IQD') || 0,
  held: payments.ledger.balance('clearing:fake', 'IQD'),
});

describe('settlement', () => {
  test('direct: the merchant account is charged and nothing is held', async () => {
    const id = await create('direct');
    await pay(id);
    assert.equal(gateway.transactions.get(refOf(id)).paidTo, 'direct');
    assert.deepEqual(ledger('direct'), { toMerchant: 0, byMerchant: 250, fees: 250, held: 0 });
  });

  test('platform: the platform account is charged and the share is owed', async () => {
    const id = await create('platform');
    await pay(id);
    assert.equal(gateway.transactions.get(refOf(id)).paidTo, 'platform');
    assert.deepEqual(ledger('platform'), { toMerchant: 9751, byMerchant: 0, fees: 250, held: 10_001 });
  });

  test('the sheet names whoever is really charged', async () => {
    const view = async (app) => (await call('GET', `/v1/app/payments/${await create(app)}`, { as: 'user:u1' })).body;
    assert.equal((await view('direct')).payeeName, 'Direct Shop');
    assert.equal((await view('platform')).payeeName, 'Super App');
  });

  test('changing the mode does not move existing orders', async () => {
    const id = await create('platform');
    payments.merchants.get('platform').settlement = 'direct';
    await pay(id);
    assert.equal(gateway.transactions.get(refOf(id)).paidTo, 'platform');
    assert.equal(ledger('platform').toMerchant, 9751);
  });

  for (const app of ['direct', 'platform']) {
    test(`${app}: refunding in parts returns every entry to zero`, async () => {
      const id = await create(app);
      await pay(id);
      for (const [key, amount] of [['r1', 3333], ['r2', 3333], ['r3', 3335]]) {
        assert.equal((await call('POST', `/v1/payments/${id}/refunds`, { as: `key-for-${app}-shop`, key, json: { amount } })).status, 201);
      }
      assert.deepEqual(ledger(app), { toMerchant: 0, byMerchant: 0, fees: 0, held: 0 });
      assert.equal(payments.orders.get(id).status, 'refunded');
    });
  }

  test('payouts are idempotent and limited to what is owed', async () => {
    await pay(await create('platform'));
    payments.recordPayout('platform', 9000, 'IQD', 'fake', 'p1');
    payments.recordPayout('platform', 9000, 'IQD', 'fake', 'p1');
    assert.equal(ledger('platform').toMerchant, 751);
    assert.throws(() => payments.recordPayout('platform', 752, 'IQD', 'fake', 'p2'), /payout_too_large/);
  });
});

describe('orders', () => {
  test('the same key returns the same order; a changed body is refused', async () => {
    assert.equal(await create(), await create());
    const changed = await call('POST', '/v1/payments', { as: 'key-for-direct-shop', key: 'c1', json: { ...input, amount: 5 } });
    assert.equal(changed.status, 409);
  });

  test('bad amounts are refused', async () => {
    for (const amount of [0, -1, 1.5, '10', null, 2 ** 60]) {
      assert.equal((await call('POST', '/v1/payments', { as: 'key-for-direct-shop', key: `k${amount}`, json: { ...input, amount } })).status, 400);
    }
  });

  test('other users and other merchants cannot see an order', async () => {
    const id = await create();
    assert.equal((await call('GET', `/v1/app/payments/${id}`, { as: 'user:u2' })).status, 404);
    assert.equal((await start(id, 'fake', 'user:u2')).status, 404);
    assert.equal((await call('GET', `/v1/payments/${id}`, { as: 'key-for-platform-shop' })).status, 404);
    assert.equal((await call('GET', `/v1/payments/${id}`, { as: 'wrong' })).status, 401);
    assert.equal((await call('GET', `/v1/app/payments/${id}`)).status, 401);
  });

  test('an unpaid order expires; a live attempt still completes', async () => {
    const idle = await create('direct', 'a');
    const live = await create('direct', 'b');
    await start(live);
    clock += 31 * 60_000;
    assert.equal((await start(idle)).body.error, 'order_expired');
    gateway.decide(refOf(live), 'paid');
    await payments.settle(refOf(live));
    assert.equal(payments.orders.get(live).status, 'paid');
  });
});

describe('attempts', () => {
  test('parallel and repeated starts share one gateway transaction', async () => {
    const id = await create();
    const [a, b] = await Promise.all([start(id), start(id)]);
    assert.equal(a.body.redirectUrl, b.body.redirectUrl);
    assert.equal(gateway.transactions.size, 1);
  });

  test('a second gateway is refused while one attempt is live', async () => {
    const id = await create('platform');
    await start(id, 'fake');
    assert.equal((await start(id, 'other')).body.error, 'attempt_in_progress');
    const view = (await call('GET', `/v1/app/payments/${id}`, { as: 'user:u1' })).body;
    assert.deepEqual(view.methods.map((m) => m.id), ['fake']);
  });

  test('a method without an account is refused', async () => {
    const id = await create('direct');
    assert.equal((await start(id, 'other')).status, 400);
    assert.equal((await start(id, 'constructor')).status, 400);
    assert.equal(payments.orders.get(id).status, 'open');
  });

  test('when the gateway gives no page, the order stays open and can be tried again', async () => {
    const id = await create();
    const real = gateway.start.bind(gateway);
    gateway.start = async () => { throw new Error('timeout'); };
    const log = console.error;
    console.error = () => {};
    assert.deepEqual([(await start(id)).status, payments.orders.get(id).status], [424, 'open']);
    console.error = log;
    gateway.start = real;
    await pay(id);
    assert.equal(payments.orders.get(id).status, 'paid');
  });

  test('a declined payment can be tried again; a paid one cannot', async () => {
    const id = await create();
    await start(id);
    gateway.decide(refOf(id), 'failed');
    assert.equal((await call('GET', `/v1/app/payments/${id}`, { as: 'user:u1' })).body.status, 'failed');
    await pay(id);
    assert.equal((await start(id)).body.error, 'order_paid');
  });
});

describe('gateway answers', () => {
  test('a forged webhook changes nothing', async () => {
    const id = await create();
    await start(id);
    await call('POST', '/v1/webhooks/fake', { json: { reference: refOf(id), status: 'paid' } });
    assert.equal(payments.orders.get(id).status, 'processing');
  });

  test('repeated webhooks post to the ledger once', async () => {
    const id = await create('platform');
    await start(id);
    gateway.decide(refOf(id), 'paid');
    await Promise.all([1, 2, 3].map(() => call('POST', '/v1/webhooks/fake', { json: { reference: refOf(id) } })));
    assert.equal(ledger('platform').held, 10_001);
    assert.equal(payments.outbox.length, 1);
  });

  test('a wrong amount goes to review and is not reported as paid', async () => {
    const id = await create();
    await start(id);
    gateway.transactions.get(refOf(id)).amount = 1;
    gateway.decide(refOf(id), 'paid');
    await payments.settle(refOf(id));
    assert.equal(payments.orders.get(id).status, 'review');
    assert.equal(payments.outbox.length, 0);
    assert.equal((await start(id)).status, 409);
  });

  test('a declined attempt that is paid later, after another, goes to review', async () => {
    const id = await create();
    await start(id);
    const first = refOf(id);
    gateway.decide(first, 'failed');
    await payments.settle(first);
    await pay(id);
    gateway.decide(first, 'paid');
    await payments.settle(first);
    assert.equal(payments.reviews[0].reason, 'paid_twice');
    assert.equal(payments.orders.get(id).status, 'paid');
  });

  test('a late payment is not undone when the newer attempt fails', async () => {
    const id = await create();
    await start(id);
    const first = refOf(id);
    gateway.decide(first, 'failed');
    await payments.settle(first);
    await start(id);
    const second = refOf(id);
    gateway.decide(first, 'paid');
    await payments.settle(first);
    gateway.decide(second, 'failed');
    await payments.settle(second);
    assert.equal(payments.orders.get(id).status, 'paid');
  });

  test('reconcile finds a payment whose webhook never came', async () => {
    const id = await create();
    await start(id);
    let asked = 0;
    const real = gateway.inquire.bind(gateway);
    gateway.inquire = (args) => { asked++; return real(args); };
    await payments.reconcile();
    assert.equal(asked, 0); // the customer is still on the page
    clock += 120_000;
    await payments.reconcile();
    await payments.reconcile();
    assert.equal(asked, 1);
    gateway.decide(refOf(id), 'paid');
    clock += 60_000;
    await payments.reconcile();
    assert.equal(payments.orders.get(id).status, 'paid');
  });
});

describe('merchant accounts', () => {
  const refund = (id, amount = 10_001) => call('POST', `/v1/payments/${id}/refunds`, { as: 'key-for-direct-shop', key: `r-${id}`, json: { amount } });

  test('a replaced account still gets checks and refunds for its payments', async () => {
    const paidBefore = await create('direct', 'a');
    await pay(paidBefore);
    const stillPaying = await create('direct', 'b');
    await start(stillPaying);
    const shop = payments.merchants.get('direct');
    shop.retiredAccounts = { fake: [shop.accounts.fake] };
    shop.accounts = { fake: { accountId: 'new' } };
    const asked = [];
    const real = gateway.inquire.bind(gateway);
    gateway.inquire = (args) => { asked.push(args.credentials.accountId); return real(args); };

    gateway.decide(refOf(stillPaying), 'paid');
    await payments.settle(refOf(stillPaying));
    assert.deepEqual(asked, ['direct']);
    assert.equal((await refund(paidBefore)).body.status, 'done');
    const paidAfter = await create('direct', 'c');
    await pay(paidAfter);
    assert.equal(gateway.transactions.get(refOf(paidAfter)).paidTo, 'new');
    assert.equal((await refund(paidAfter)).body.status, 'done');
    assert.deepEqual([...gateway.refunds.values()].map((r) => r.from), ['direct', 'new']);
  });

  test('without the old account a refund stops instead of using the new one', async () => {
    const id = await create();
    await pay(id);
    payments.merchants.get('direct').accounts = { fake: { accountId: 'new' } };
    assert.equal((await refund(id)).body.error, 'account_missing');
    assert.equal(gateway.refunds.size, 0);
    assert.deepEqual(payments.orders.get(id).refunds, []);
  });

  test('a webhook is checked with the key of the account that was paid', async () => {
    const id = await create();
    await start(id);
    const seen = [];
    gateway.verifyWebhook = (body, headers, credentials) => {
      seen.push(credentials.accountId);
      if (headers['x-key'] !== credentials.accountId) throw new Error('bad signature');
    };
    gateway.decide(refOf(id), 'paid');
    const hook = (key) => call('POST', '/v1/webhooks/fake', { headers: { 'x-key': key }, json: { reference: refOf(id) } });
    assert.equal((await hook('platform')).status, 400);
    assert.equal(payments.orders.get(id).status, 'processing');
    assert.equal((await hook('direct')).status, 200);
    assert.equal(payments.orders.get(id).status, 'paid');
    assert.deepEqual(seen, ['direct', 'direct']);
  });

  test('accounts need different ids', () => {
    const build = (accounts, retiredAccounts) => () => new Payments({
      gateways: [gateway], returnUrl: url,
      merchants: [{ miniAppId: 'm', payeeName: 'M', apiKey: 'k'.repeat(16), webhookSecret: 's'.repeat(16), settlement: 'direct', accounts, retiredAccounts }],
    });
    assert.throws(build({ fake: {} }), /needs an accountId/);
    assert.throws(build({ fake: { accountId: 'a' } }, { fake: [{ accountId: 'a' }] }), /must differ/);
    build({ fake: { accountId: 'a' } }, { fake: [{ accountId: 'b' }] })();
  });
});

describe('refunds', () => {
  const refund = (id, key, amount) => call('POST', `/v1/payments/${id}/refunds`, { as: 'key-for-direct-shop', key, json: { amount } });

  test('never more than was paid, never twice for one key', async () => {
    const id = await create();
    assert.equal((await refund(id, 'early', 1)).body.error, 'not_paid');
    await pay(id);
    await Promise.all([refund(id, 'r1', 10_000), refund(id, 'r1', 10_000)]);
    assert.equal(payments.orders.get(id).refunded, 10_000);
    assert.equal((await refund(id, 'r2', 2)).body.error, 'refund_too_large');
  });

  test('a refund with a lost answer stays reserved and can be retried', async () => {
    const id = await create();
    await pay(id);
    const real = gateway.refund.bind(gateway);
    gateway.refund = async () => { throw new Error('timeout'); };
    const log = console.error;
    console.error = () => {};
    assert.equal((await refund(id, 'r1', 10_001)).status, 500);
    console.error = log;
    gateway.refund = real;
    assert.equal((await refund(id, 'r2', 1)).body.error, 'refund_too_large');
    assert.equal((await refund(id, 'r1', 10_001)).status, 201);
    assert.equal(gateway.refunds.size, 1);
  });
});

test('a refund the gateway refuses is over and frees the amount', async () => {
  const id = await create();
  await pay(id);
  const refund = (key) => call('POST', `/v1/payments/${id}/refunds`, { as: 'key-for-direct-shop', key, json: { amount: 10_001 } });
  const real = gateway.refund.bind(gateway);
  gateway.refund = async () => { throw new GatewayRefused('limit'); };
  const log = console.error;
  console.error = () => {};
  const refused = (await refund('r1')).body;
  assert.deepEqual([refused.status, refused.reason], ['failed', 'limit']);
  console.error = log;
  gateway.refund = real;
  assert.equal((await refund('r1')).body.status, 'failed');
  assert.equal(payments.orders.get(id).refunded, 0);
  assert.equal((await refund('r2')).body.status, 'done');
});

describe('events', () => {
  test('are signed, and kept until delivered', async () => {
    const id = await create();
    await pay(id);
    sendFails = true;
    await payments.flushEvents();
    assert.equal(payments.outbox.length, 1);
    sendFails = false;
    await payments.flushEvents();
    assert.equal(payments.outbox.length, 0);
    const [{ headers, body }] = sent;
    const header = headers['x-payment-signature'];
    const at = { nowSeconds: clock / 1000 };
    assert.equal(JSON.parse(body).paymentId, id);
    assert.equal(verifyEvent('secret-one-000000', header, body, at), true);
    assert.equal(verifyEvent('secret-two-000000', header, body, at), false);
    assert.equal(verifyEvent('secret-one-000000', header, body.replace('10001', '1'), at), false);
    assert.equal(verifyEvent('secret-one-000000', header, body, { nowSeconds: clock / 1000 + 301 }), false);
    assert.equal(verifyEvent('secret-one-000000', undefined, body, at), false);
    assert.equal(signEvent('secret-one-000000', clock / 1000, body), header);
  });
});

test('whole flow over HTTP, through the hosted page', async () => {
  const id = await create();
  const { body } = await start(id);
  assert.match(await (await fetch(body.redirectUrl)).text(), /10001 IQD/);
  const done = await fetch(body.redirectUrl, { method: 'POST', body: new URLSearchParams({ status: 'paid' }), redirect: 'manual' });
  assert.equal(done.headers.get('location'), body.returnUrl);
  assert.equal((await call('GET', `/v1/payments/${id}`, { as: 'key-for-direct-shop' })).body.status, 'paid');
});

describe('hardening', () => {
  const post = (json, key = 'h1') => call('POST', '/v1/payments', { as: 'key-for-direct-shop', key, json: { ...input, ...json } });

  test('odd order fields are refused', async () => {
    for (const [json, error] of [
      [{ currency: ['IQD'] }, 'invalid_currency'],
      [{ orderRef: 'x'.repeat(201) }, 'invalid_order_ref'],
      [{ userId: 'x'.repeat(201) }, 'invalid_user'],
      [{ description: 'Two \u202Estrihs' }, 'invalid_description'],
      [{ description: 'Two\nshirts' }, 'invalid_description'],
    ]) assert.deepEqual(await post(json), { status: 400, body: { error } });
    assert.equal((await post({}, 'k'.repeat(201))).body.error, 'idempotency_key_too_long');
    assert.equal((await post({ description: 'قميصان، 2' })).status, 201);
  });

  test('a merchant without a real key is a setup error, not an open door', () => {
    const shop = { miniAppId: 'm', payeeName: 'M', apiKey: 'a'.repeat(16), webhookSecret: 'b'.repeat(16), settlement: 'platform' };
    const build = (...merchants) => () => new Payments({ gateways: [], returnUrl: url, merchants });
    build(shop)();
    for (const apiKey of [undefined, '', 'short']) assert.throws(build({ ...shop, apiKey }), /apiKey must have/);
    assert.throws(build({ ...shop, webhookSecret: '' }), /webhookSecret must have/);
    assert.throws(build(shop, { ...shop, miniAppId: 'n' }), /same apiKey/);
    assert.throws(build(shop, { ...shop, apiKey: 'c'.repeat(16) }), /listed twice/);
    assert.throws(build({ ...shop, payeeName: 'M\u202E' }), /bad payeeName/);
  });

  test('no key, no access', async () => {
    assert.equal((await call('POST', '/v1/payments', { key: 'x', json: input })).status, 401);
  });

  test('other web sites cannot use the demo server', async () => {
    const handler = demoShopHandler({ payments, miniAppId: 'direct', next: (_, res) => res.end('next') });
    const ask = async (path, headers) => {
      let status = 200;
      await handler({ method: 'POST', url: path, headers }, { writeHead: (s) => { status = s; }, end() {} });
      return status;
    };
    const order = '/demo-shop/orders?settlement=direct&user=u1';
    assert.equal(await ask(order, { host: 'localhost:8083', origin: 'http://localhost:55414' }), 201);
    assert.equal(await ask(order, { host: 'localhost:8083' }), 201);
    assert.equal(await ask(order, { host: 'localhost:8083', origin: 'https://evil.example' }), 403);
    assert.equal(await ask(order, { host: 'localhost:8083', origin: 'http://localhost.evil.example' }), 403);
    assert.equal(await ask(order, { host: 'evil.example:8083', origin: 'http://evil.example:8083' }), 403);
    assert.equal(await ask('/v1/payments', { host: 'evil.example:8083' }), 403);
  });
});
