// ZainCash Payment Gateway v2 (https://docs.zaincash.iq). IQD only.
//
// Written from the docs' text and two open source clients, which disagree on
// where the transaction fields sit in a response (top level, or inside
// `transactionDetails`), so both are read. Run `npm run check:zaincash` to
// see what the real test environment answers.

import { createHmac, timingSafeEqual } from 'node:crypto';
import { GatewayRefused } from './gateway-errors.js';
import { requestJson } from './http-json.js';

const PATH = '/api/v2/payment-gateway/transaction';
const PAY = 'payment:read payment:write';
const REVERSE = 'reverse:read reverse:write';
const PAGE_SIZE = 100;

export class ZainCashGateway {
  constructor({ id = 'zaincash', label = 'ZainCash', baseUrl = 'https://pg-api-uat.zaincash.iq', language = 'ar', serviceType = 'Mini app order', timeoutMs = 15_000, refundRetryDelayMs = 120_000, now = Date.now } = {}) {
    Object.assign(this, { id, label, baseUrl, language, serviceType, timeoutMs, refundRetryDelayMs, now });
    this.tokens = new Map();
  }

  supports({ currency, decimals }) {
    return currency === 'IQD' && decimals === 0;
  }

  async start({ reference, amount, currency, credentials, returnUrl }) {
    const raw = await this.#call('POST', `${PATH}/init`, PAY, credentials, {
      language: this.language,
      externalReferenceId: reference,
      orderId: reference,
      serviceType: this.serviceType,
      amount: { value: String(amount), currency },
      redirectUrls: { successUrl: returnUrl, failureUrl: returnUrl },
    });
    const gatewayId = details(raw).transactionId;
    if (typeof gatewayId !== 'string' || typeof raw.redirectUrl !== 'string') throw new Error('zaincash: init without transactionId or redirectUrl');
    if (new URL(raw.redirectUrl).protocol !== 'https:') throw new Error('zaincash: redirectUrl is not https');
    return { redirectUrl: raw.redirectUrl, gatewayId };
  }

  async inquire({ gatewayId, credentials }) {
    const raw = await this.#call('GET', `${PATH}/inquiry/${encodeURIComponent(gatewayId)}`, PAY, credentials);
    const found = details(raw);
    const status = {
      SUCCESS: 'paid', COMPLETED: 'paid', PARTIALLY_REFUNDED: 'paid',
      FAILED: 'failed', EXPIRED: 'failed', REFUNDED: 'failed',
    }[String(raw.status ?? found.status).toUpperCase()] ?? 'pending';
    // A missing amount becomes NaN, which never equals the order's.
    return { status, amount: Number(found.amount?.value ?? NaN), currency: found.amount?.currency };
  }

  /**
   * ZainCash runs a repeated refund call again, so our refund id travels as
   * the `reason` and is looked up before any second try.
   */
  async refund(request) {
    try {
      await this.#refund(request);
    } catch (error) {
      // On a retry a refusal may only mean that the first call went through.
      if (request.lastTriedAt === null || !(error instanceof GatewayRefused)) throw error;
      throw new Error(`zaincash: retried refund refused, check it by hand: ${error.message}`);
    }
  }

  async #refund({ gatewayId, amount, total, refundedBefore, idempotencyKey, firstTriedAt, lastTriedAt, credentials }) {
    if (lastTriedAt !== null) {
      // Give a call that is still running time to appear in the list.
      if (this.now() - lastTriedAt < this.refundRetryDelayMs) throw new Error('zaincash: refund tried moments ago, retry later');
      const earlier = await this.#findRefund(idempotencyKey, firstTriedAt, credentials);
      if (earlier.some((r) => r.status === 'COMPLETED')) return;
      if (earlier.some((r) => r.status !== 'FAILED')) throw new Error('zaincash: refund still pending');
    }
    const full = amount === total && refundedBefore === 0;
    const raw = await this.#call('POST', `${PATH}/${full ? 'reverse' : 'partial-reverse'}`, REVERSE, credentials, {
      transactionId: gatewayId, reason: idempotencyKey, ...(full ? {} : { amount: String(amount) }),
    });
    // A refused refund still answers HTTP 200.
    if (raw.status === 'FAILED' || raw.err) throw new GatewayRefused(raw.errorMessage ?? raw.err?.msg ?? 'refund refused');
    if (raw.status !== 'COMPLETED') throw new Error(`zaincash: refund is ${raw.status}`);
  }

  /** Production only: ZainCash sends no webhooks from its test environment. */
  webhookReference(rawBody) {
    return decodePart(webhookToken(rawBody)[1]).data.merchantReferenceId;
  }

  /** With the API key of the account that was paid. */
  verifyWebhook(rawBody, _headers, { apiKey }) {
    if (!apiKey) throw new Error('zaincash: this account has no apiKey to check webhooks with');
    const [header, payload, signature] = webhookToken(rawBody);
    if (decodePart(header).alg !== 'HS256') throw new Error('zaincash: bad algorithm');
    const expected = createHmac('sha256', apiKey).update(`${header}.${payload}`).digest();
    const actual = Buffer.from(signature, 'base64url');
    if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) throw new Error('zaincash: bad signature');
  }

  async #findRefund(reason, since, credentials) {
    const found = [];
    for (let page = 0; ; page++) {
      const rows = await this.#call('GET', `${PATH}/reversals`, REVERSE, credentials, { fromDate: since - 60_000, page, size: PAGE_SIZE });
      if (!Array.isArray(rows)) throw new Error('zaincash: unexpected reversals answer');
      found.push(...rows.filter((r) => r.reason === reason));
      if (rows.length < PAGE_SIZE) return found;
    }
  }

  async #token(scope, credentials, fresh) {
    const key = JSON.stringify([credentials.clientId, scope]);
    const cached = this.tokens.get(key);
    if (!fresh && cached && cached.until > this.now()) return cached.token;
    const form = new URLSearchParams({ grant_type: 'client_credentials', client_id: credentials.clientId, client_secret: credentials.clientSecret, scope });
    const { status, body } = await this.#send('POST', '/oauth2/token', { 'content-type': 'application/x-www-form-urlencoded' }, form.toString());
    if (status !== 200 || typeof body?.access_token !== 'string') throw new Error(`zaincash: token answered ${status}`);
    this.tokens.set(key, { token: body.access_token, until: this.now() + (Number(body.expires_in ?? 60) - 30) * 1000 });
    return body.access_token;
  }

  async #call(method, path, scope, credentials, json) {
    const once = async (fresh) => this.#send(method, path, {
      authorization: `Bearer ${await this.#token(scope, credentials, fresh)}`,
      ...(json && { 'content-type': 'application/json' }),
    }, json && JSON.stringify(json));
    let answer = await once(false);
    if (answer.status === 401) answer = await once(true); // rejected before doing anything
    const { status, body } = answer;
    if (status >= 200 && status < 300 && body && typeof body === 'object') return body;
    const message = `zaincash: ${path} answered ${status} ${body?.code ?? ''} ${body?.message ?? body?.detail ?? ''}`.trim();
    if (status >= 400 && status < 500 && status !== 408 && status !== 429) throw new GatewayRefused(message);
    throw new Error(message);
  }

  #send(method, path, headers, body) {
    return requestJson(this.baseUrl, { method, path, headers, body, timeoutMs: this.timeoutMs });
  }
}

const webhookToken = (rawBody) => String(JSON.parse(rawBody).webhook_token).split('.');
const decodePart = (part) => JSON.parse(Buffer.from(part, 'base64url').toString('utf8'));
const details = (raw) => raw.transactionDetails ?? raw;
