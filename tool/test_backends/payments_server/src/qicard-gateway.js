// QiCard payment gateway (https://developers-gate.qi.iq). Cards on Qi's hosted
// page, with 3-D Secure. "Pay with SuperQi" is documented for Qi's mobile SDK
// only, not for this page. IQD only here.

import { GatewayRefused } from './gateway-errors.js';
import { requestJson } from './http-json.js';

export class QiCardGateway {
  constructor({ id = 'qicard', label = 'QiCard', baseUrl = 'https://uat-sandbox-3ds-api.qi.iq', locale = 'ar_IQ', notificationUrl, timeoutMs = 15_000 } = {}) {
    Object.assign(this, { id, label, baseUrl, locale, notificationUrl, timeoutMs });
  }

  supports({ currency, decimals }) {
    return currency === 'IQD' && decimals === 0;
  }

  async start({ reference, amount, currency, credentials, returnUrl }) {
    const raw = await this.#call('POST', '/api/v1/payment', credentials, {
      requestId: reference, amount, currency, locale: this.locale,
      finishPaymentUrl: returnUrl, notificationUrl: this.notificationUrl,
    });
    if (typeof raw.paymentId !== 'string' || typeof raw.formUrl !== 'string') throw new Error('qicard: no paymentId or formUrl');
    if (new URL(raw.formUrl).protocol !== 'https:') throw new Error('qicard: formUrl is not https');
    return { redirectUrl: raw.formUrl, gatewayId: raw.paymentId };
  }

  async inquire({ gatewayId, credentials }) {
    const raw = await this.#call('GET', `/api/v1/payment/${encodeURIComponent(gatewayId)}/status`, credentials);
    const known = { SUCCESS: 'paid', FAILED: 'failed', ERROR: 'failed', AUTHENTICATION_FAILED: 'failed', EXPIRED: 'failed' }[String(raw.status).toUpperCase()] ?? 'pending';
    return { status: raw.canceled === true ? 'failed' : known, amount: Number(raw.confirmedAmount ?? raw.amount ?? NaN), currency: raw.currency };
  }

  async refund({ gatewayId, amount, idempotencyKey, lastTriedAt, credentials }) {
    let raw;
    try {
      raw = await this.#call('POST', `/api/v1/payment/${encodeURIComponent(gatewayId)}/refund`, credentials, { requestId: idempotencyKey, amount });
    } catch (error) {
      // Qi wants a new requestId for each refund. When a second try is turned
      // down, the first may have worked: a person has to look.
      if (error instanceof GatewayRefused && lastTriedAt !== null) throw new Error(`qicard: retry refused, check the first refund: ${error.message}`);
      throw error;
    }
    if (raw.status === 'FAILED') {
      // Qi often gives no reason, so keep its ids: support can look them up.
      const { resultCode, resultDescription } = raw.details ?? {};
      throw new GatewayRefused(`qicard: refund FAILED ${JSON.stringify({ paymentId: gatewayId, refundId: raw.refundId, requestId: idempotencyKey, resultCode, resultDescription, message: raw.message })}`);
    }
    if (raw.status !== 'SUCCESS') throw new Error(`qicard: refund is ${raw.status}`);
  }

  /** Only a hint, like every webhook here: `inquire` decides. */
  webhookReference(rawBody) {
    return JSON.parse(rawBody).requestId;
  }

  async #call(method, path, { username, password, terminalId }, json) {
    const { status, body } = await requestJson(this.baseUrl, {
      method, path, timeoutMs: this.timeoutMs, body: json && JSON.stringify(json),
      headers: {
        authorization: `Basic ${Buffer.from(`${username}:${password}`).toString('base64')}`,
        'x-terminal-id': terminalId, ...(json && { 'content-type': 'application/json' }),
      },
    });
    if (status >= 200 && status < 300 && body && typeof body === 'object') return body;
    const message = `qicard: ${method} ${path} answered ${status} ${body?.error?.code ?? ''} ${body?.error?.message ?? body?.error?.description ?? ''}`.trim();
    if (status >= 400 && status < 500 && status !== 408 && status !== 429) throw new GatewayRefused(message);
    throw new Error(message);
  }
}
