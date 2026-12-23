// Asks QiCard's sandbox for a payment page and its status. No money moves.
// `npm run check:qicard`

import { randomUUID } from 'node:crypto';
import { QiCardGateway } from '../src/qicard-gateway.js';

const { QICARD_BASE_URL: baseUrl, QICARD_USERNAME: username, QICARD_PASSWORD: password, QICARD_TERMINAL_ID: terminalId } = process.env;
if (!/sandbox/.test(baseUrl ?? '')) throw new Error('Sandbox only');
const credentials = { username, password, terminalId };
const gateway = new QiCardGateway({ baseUrl, notificationUrl: 'https://example.com/payment-webhook' });

try {
  const { redirectUrl, gatewayId } = await gateway.start({ reference: randomUUID(), amount: 1000, currency: 'IQD', credentials, returnUrl: 'https://example.com/payment-return' });
  console.log('start    OK ', redirectUrl);
  const answer = await gateway.inquire({ gatewayId, credentials });
  console.log('inquire  OK ', answer);
  const good = answer.status === 'pending' && answer.amount === 1000 && answer.currency === 'IQD';
  console.log(good ? '\nReady: npm run start:qicard' : '\nUnexpected status or amount: the adapter needs a fix before use.');
  process.exitCode = good ? 0 : 1;
} catch (error) {
  console.error('FAILED   ', error.message);
  process.exitCode = 1;
}
