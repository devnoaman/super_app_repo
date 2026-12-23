// TEST ONLY. `npm start` uses the fake gateway; `start:zaincash`,
// `start:qicard` and `start:all` add the real test environments.

import http from 'node:http';
import { demoShopHandler } from '../src/demo-shop.js';
import { FakeGateway } from '../src/fake-gateway.js';
import { Payments } from '../src/payments.js';
import { QiCardGateway } from '../src/qicard-gateway.js';
import { paymentsHandler } from '../src/server.js';
import { ZainCashGateway } from '../src/zaincash-gateway.js';

const env = process.env;
const port = Number(env.PORT ?? 8083);
const publicUrl = env.PUBLIC_URL ?? `http://localhost:${port}`;
const fakeGateway = new FakeGateway({ publicUrl });
const gateways = [fakeGateway];
const accounts = (account) => ({ fake: { accountId: account } });
const direct = accounts('shop');
const platform = accounts('platform');

if (env.ZAINCASH_CLIENT_ID) {
  if (!/uat/.test(env.ZAINCASH_BASE_URL ?? '')) throw new Error('This server is for ZainCash\'s test environment only');
  gateways.unshift(new ZainCashGateway({ baseUrl: env.ZAINCASH_BASE_URL }));
  // ZainCash publishes one test merchant, so both modes charge the same one.
  direct.zaincash = platform.zaincash = { accountId: 'zaincash-uat', clientId: env.ZAINCASH_CLIENT_ID, clientSecret: env.ZAINCASH_CLIENT_SECRET };
}

if (env.QICARD_TERMINAL_ID) {
  if (!/sandbox/.test(env.QICARD_BASE_URL ?? '')) throw new Error('This server is for QiCard\'s sandbox only');
  // Qi requires a webhook address, but can't reach this machine.
  gateways.unshift(new QiCardGateway({ baseUrl: env.QICARD_BASE_URL, notificationUrl: env.NOTIFICATION_URL ?? 'https://example.com/payment-webhook' }));
  direct.qicard = platform.qicard = { accountId: 'qicard-uat', username: env.QICARD_USERNAME, password: env.QICARD_PASSWORD, terminalId: env.QICARD_TERMINAL_ID };
}

const payments = new Payments({
  gateways,
  // The app closes the page when it reaches this address and never loads it.
  // Gateways may refuse a localhost address.
  returnUrl: env.RETURN_URL ?? (gateways.length > 1 ? 'https://example.com/payment-return' : `${publicUrl}/v1/return`),
  platform: { name: 'Super App', accounts: platform },
  merchants: [
    { miniAppId: 'direct-shop', payeeName: 'Direct Shop', apiKey: 'test-key-direct-0000', webhookUrl: 'http://localhost:8082/payments', webhookSecret: 'test-secret-1-0000', settlement: 'direct', feeBps: 250, accounts: direct },
    { miniAppId: 'platform-shop', payeeName: 'Platform Shop', apiKey: 'test-key-platform-0000', webhookUrl: 'http://localhost:8082/payments', webhookSecret: 'test-secret-2-0000', settlement: 'platform', feeBps: 250 },
    { miniAppId: 'dev-mini-app', payeeName: 'Demo Shop', apiKey: 'test-key-demo-0000', webhookUrl: 'http://localhost:8082/payments', webhookSecret: 'test-secret-3-0000', settlement: 'direct', feeBps: 250, accounts: direct },
  ],
});

// Anyone can claim to be anyone. Loopback only, for that reason.
const authenticateUser = (req) => /^Bearer test-user:([\w-]+)$/.exec(req.headers.authorization ?? '')?.[1] ?? null;
const handler = demoShopHandler({ payments, miniAppId: 'dev-mini-app', publicHost: new URL(publicUrl).host, next: paymentsHandler({ payments, authenticateUser, fakeGateway }) });

http.createServer(handler).listen(port, '127.0.0.1', () => {
  console.log(`TEST payments server on ${publicUrl} (${gateways.map((g) => g.label).join(', ')})`);
});
setInterval(() => payments.reconcile().then(() => payments.flushEvents()), 5000);
