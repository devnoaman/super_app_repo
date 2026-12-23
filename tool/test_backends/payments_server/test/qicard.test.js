// The adapter against a stand-in for QiCard; `npm run check:qicard` talks to
// the real sandbox.

import assert from 'node:assert/strict';
import http from 'node:http';
import { afterEach, beforeEach, test } from 'node:test';
import { GatewayRefused } from '../src/gateway-errors.js';
import { QiCardGateway } from '../src/qicard-gateway.js';

const credentials = { username: 'u', password: 'p', terminalId: '7' };
let server, gateway, seen, answer;

beforeEach(async () => {
  seen = [];
  server = http.createServer(async (req, res) => {
    let body = '';
    for await (const chunk of req) body += chunk;
    seen.push({ method: req.method, url: req.url, headers: req.headers, json: body && JSON.parse(body) });
    res.writeHead(answer[0], { 'content-type': 'application/json' });
    res.end(JSON.stringify(answer[1]));
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  gateway = new QiCardGateway({ baseUrl: `http://127.0.0.1:${server.address().port}`, notificationUrl: 'https://shop.example/hook' });
});
afterEach(() => new Promise((done) => { server.closeAllConnections(); server.close(done); }));

test('start sends the order and the terminal', async () => {
  answer = [200, { paymentId: 'p-1', formUrl: 'https://qi.example/form', status: 'CREATED' }];
  const started = await gateway.start({ reference: 'ref-1', amount: 1000, currency: 'IQD', credentials, returnUrl: 'https://shop.example/back' });
  assert.deepEqual(started, { redirectUrl: 'https://qi.example/form', gatewayId: 'p-1' });
  const [{ headers, json }] = seen;
  assert.equal(headers.authorization, `Basic ${Buffer.from('u:p').toString('base64')}`);
  assert.equal(headers['x-terminal-id'], '7');
  assert.deepEqual(json, { requestId: 'ref-1', amount: 1000, currency: 'IQD', locale: 'ar_IQ', finishPaymentUrl: 'https://shop.example/back', notificationUrl: 'https://shop.example/hook' });
});

test('statuses', async () => {
  const ask = async (raw) => {
    answer = [200, { amount: 1000, currency: 'IQD', ...raw }];
    return (await gateway.inquire({ gatewayId: 'p-1', credentials })).status;
  };
  assert.equal(await ask({ status: 'SUCCESS' }), 'paid');
  assert.equal(await ask({ status: 'SUCCESS', canceled: true }), 'failed');
  assert.equal(await ask({ status: 'AUTHENTICATION_FAILED' }), 'failed');
  assert.equal(await ask({ status: 'FORM_SHOWED' }), 'pending');
  assert.equal(await ask({ status: 'SOMETHING_NEW' }), 'pending');
});

test('refunds: refused, lost and retried answers differ', async () => {
  const refund = (lastTriedAt = null) => gateway.refund({ gatewayId: 'p-1', amount: 400, idempotencyKey: 'ref_1', lastTriedAt, credentials });
  const lost = (error) => !(error instanceof GatewayRefused);
  answer = [200, { status: 'SUCCESS' }];
  await refund();
  assert.deepEqual(seen[0].json, { requestId: 'ref_1', amount: 400 });
  answer = [200, { status: 'FAILED', refundId: 'r-9' }];
  await assert.rejects(refund(), (error) => error instanceof GatewayRefused && /p-1.*r-9.*ref_1/.test(error.message));
  answer = [200, { status: 'PROCESSING' }];
  await assert.rejects(refund(), lost);
  answer = [500, {}];
  await assert.rejects(refund(), lost);
  answer = [400, { error: { code: 20, message: 'REFUND_ERROR' } }];
  await assert.rejects(refund(), GatewayRefused);
  await assert.rejects(refund(1), lost);
});
