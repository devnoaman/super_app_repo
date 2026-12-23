// Asks the real ZainCash test environment for a page and its status, and
// shows the shape of the answers. No money moves. `npm run check:zaincash`

import { randomUUID } from 'node:crypto';
import { ZainCashGateway } from '../src/zaincash-gateway.js';

const { ZAINCASH_BASE_URL: baseUrl, ZAINCASH_CLIENT_ID: clientId, ZAINCASH_CLIENT_SECRET: clientSecret } = process.env;
if (!/uat/.test(baseUrl ?? '')) throw new Error('Test environment only');
const credentials = { clientId, clientSecret };
const gateway = new ZainCashGateway({ baseUrl });

try {
  const { redirectUrl, gatewayId } = await gateway.start({ reference: randomUUID(), amount: 1000, currency: 'IQD', credentials, returnUrl: 'https://example.com/payment-return' });
  console.log('start    OK ', redirectUrl);
  const answer = await gateway.inquire({ gatewayId, credentials });
  console.log('inquire  OK ', answer);
  const good = answer.status === 'pending' && answer.amount === 1000 && answer.currency === 'IQD';
  console.log(good ? '\nReady: npm run start:zaincash' : '\nUnexpected status or amount: the adapter needs a fix before use.');
  process.exitCode = good ? 0 : 1;
} catch (error) {
  console.error('FAILED   ', error.message);
  process.exitCode = 1;
}
