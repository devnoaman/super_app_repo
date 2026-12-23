// Payment orders for mini apps. The settlement mode of a merchant decides
// whose gateway account is charged and what the ledger records:
//
//   direct    the merchant's own account. The platform never holds the money;
//             commission becomes a debt the merchant is invoiced for.
//   platform  the platform's account. The merchant's share becomes a debt the
//             platform pays out later; commission is kept.
//
// Nothing else (mini app, super app, API) depends on the mode.

import { createHash, createHmac, randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';
import { GatewayRefused } from './gateway-errors.js';
import { Ledger } from './ledger.js';

export class PaymentError extends Error {
  constructor(status, code, message = code) {
    super(message);
    Object.assign(this, { status, code });
  }
}

const fail = (status, code, message) => {
  throw new PaymentError(status, code, message);
};
const newId = (prefix) => `${prefix}_${randomBytes(16).toString('hex')}`;
const sha256 = (text) => createHash('sha256').update(text).digest();
const sameSecret = (a, b) => timingSafeEqual(sha256(a), sha256(b));

/** How long the customer is left alone on the gateway's page. */
const FIRST_CHECK_MS = 120_000;
const NEXT_CHECK_MS = 60_000;

/** For references, user ids and idempotency keys. */
const MAX_ID = 200;
/** For API keys and webhook secrets. Make them with `openssl rand -hex 32`. */
const MIN_SECRET = 16;

const isId = (value) => typeof value === 'string' && value.length > 0 && value.length <= MAX_ID;
/** Control characters, line breaks, and the ones that reorder text. */
const HIDDEN = /[\u0000-\u001f\u007f-\u009f\u2028-\u202e\u2066-\u2069]/;

/** Statuses the customer can still pay from. */
const PAYABLE = new Set(['open', 'failed', 'processing']);

export class Payments {
  /**
   * merchants: { miniAppId, payeeName, apiKey, webhookUrl, webhookSecret,
   *              settlement: 'direct' | 'platform', feeBps,
   *              accounts, retiredAccounts }                // direct only
   * platform:  { name, accounts, retiredAccounts }
   *
   * accounts:        { [gatewayId]: { accountId, ...credentials } } new payments
   * retiredAccounts: { [gatewayId]: [the same, ...] }  replaced ones
   *
   * To replace an account, move it to retiredAccounts and give the new one
   * another accountId. Payments made with the old one are still checked and
   * refunded there.
   */
  constructor({ merchants, platform = { name: '', accounts: {} }, gateways, returnUrl, now = Date.now, send = httpSend, ttlMs = 30 * 60_000 }) {
    this.merchants = new Map();
    for (const m of merchants) {
      if (!['direct', 'platform'].includes(m.settlement)) throw new Error(`${m.miniAppId}: settlement must be direct or platform`);
      const feeBps = m.feeBps ?? 0;
      if (!Number.isInteger(feeBps) || feeBps < 0 || feeBps > 10_000) throw new Error(`${m.miniAppId}: bad feeBps`);
      checkMerchant(m, this.merchants);
      checkAccounts(m.miniAppId, m);
      this.merchants.set(m.miniAppId, { ...m, feeBps });
    }
    if (HIDDEN.test(platform.name)) throw new Error('platform: bad name');
    checkAccounts('platform', platform);
    this.gateways = new Map(gateways.map((g) => [g.id, g]));
    Object.assign(this, { platform, returnUrl, now, send, ttlMs });
    this.ledger = new Ledger();
    this.orders = new Map();
    this.attempts = new Map(); // reference -> { reference, order, gatewayId, status, redirectUrl }
    this.idempotency = new Map();
    this.outbox = [];
    this.reviews = []; // money that needs a person
    this.locks = new Map();
  }

  merchantByKey(apiKey) {
    for (const m of this.merchants.values()) if (sameSecret(m.apiKey, apiKey)) return m;
    return fail(401, 'unauthorized');
  }

  // --- Mini app backend ----------------------------------------------------

  createOrder(merchant, input, idempotencyKey) {
    const { amount, currency, decimals, orderRef, userId, description = '' } = input ?? {};
    if (!Number.isSafeInteger(amount) || amount <= 0) fail(400, 'invalid_amount');
    if (typeof currency !== 'string' || !/^[A-Z]{3}$/.test(currency)) fail(400, 'invalid_currency');
    if (!Number.isInteger(decimals) || decimals < 0 || decimals > 3) fail(400, 'invalid_decimals');
    if (!isId(userId)) fail(400, 'invalid_user');
    if (!isId(orderRef)) fail(400, 'invalid_order_ref');
    if (typeof description !== 'string' || description.length > 200 || HIDDEN.test(description)) fail(400, 'invalid_description');
    return this.#once(`order:${merchant.miniAppId}`, idempotencyKey, [amount, currency, decimals, orderRef, userId, description], () => {
      const order = {
        id: newId('pay'), miniAppId: merchant.miniAppId, amount, currency, decimals, orderRef, userId, description,
        // Fixed at creation: changing a merchant later never moves an old order.
        settlement: merchant.settlement, feeBps: merchant.feeBps,
        status: 'open', refunded: 0, refunds: [], attempt: null, expiresAt: this.now() + this.ttlMs,
      };
      this.orders.set(order.id, order);
      return order;
    });
  }

  orderOf(merchant, id) {
    const order = this.orders.get(id);
    if (!order || order.miniAppId !== merchant.miniAppId) fail(404, 'not_found');
    this.#expire(order);
    return order;
  }

  async refund(merchant, id, amount, idempotencyKey) {
    const order = this.orderOf(merchant, id);
    return this.#lock(order.id, async () => {
      const account = order.attempt && this.#accountOf(order.attempt);
      // Never through another account: that one didn't get the money.
      if (order.status === 'paid' && !account) fail(409, 'account_missing');
      const refund = this.#once(`refund:${id}`, idempotencyKey, [amount], () => {
        if (order.status !== 'paid') fail(409, 'not_paid');
        if (!Number.isSafeInteger(amount) || amount <= 0) fail(400, 'invalid_amount');
        // Unfinished refunds count too, so a retry can't refund twice.
        const reserved = order.refunds.filter((r) => r.status !== 'failed').reduce((sum, r) => sum + r.amount, 0);
        if (reserved + amount > order.amount) fail(409, 'refund_too_large');
        const created = { id: newId('ref'), amount, status: 'pending', firstTriedAt: this.now(), lastTriedAt: null };
        order.refunds.push(created);
        return created;
      });
      if (refund.status !== 'pending') return refund;
      const { lastTriedAt } = refund;
      refund.lastTriedAt = this.now();
      try {
        await this.gateways.get(order.attempt.gatewayId).refund({
          reference: order.attempt.reference, gatewayId: order.attempt.transactionId, amount, total: order.amount, refundedBefore: order.refunded,
          idempotencyKey: refund.id, firstTriedAt: refund.firstTriedAt, lastTriedAt, credentials: account,
        });
      } catch (error) {
        // Refused: over, and the amount is free again. Otherwise it stays
        // pending: retry with the same key.
        if (!(error instanceof GatewayRefused)) throw error;
        console.error(`refund ${refund.id} refused: ${error.message}`);
        refund.status = 'failed';
        refund.reason = error.message;
        return refund;
      }
      refund.status = 'done';
      const feeBefore = this.#fee(order, order.amount - order.refunded);
      order.refunded += amount;
      const feeBack = feeBefore - this.#fee(order, order.amount - order.refunded);
      if (order.refunded === order.amount) order.status = 'refunded';
      this.ledger.post(refund.id, order.currency, order.settlement === 'platform'
        ? [[`payable:${order.miniAppId}`, amount - feeBack], ['revenue:fees', feeBack], [`clearing:${order.attempt.gatewayId}`, -amount]]
        : [['revenue:fees', feeBack], [`receivable:${order.miniAppId}`, -feeBack]]);
      this.#notify(order, 'payment.refunded');
      return refund;
    });
  }

  // --- Super app -----------------------------------------------------------

  /** What the payment sheet shows. The user must be the one who ordered. */
  async forUser(userId, id, { refresh = true } = {}) {
    const order = this.orders.get(id);
    if (!order || order.userId !== userId) fail(404, 'not_found');
    if (refresh && order.attempt?.status === 'live') await this.settle(order.attempt.reference).catch(() => {});
    this.#expire(order);
    return this.#appView(order);
  }

  /**
   * Opens the gateway page, or returns the one already open. Only one attempt
   * is live per order, so two pages can never both charge the customer.
   */
  async startAttempt(userId, id, gatewayId) {
    await this.forUser(userId, id);
    const order = this.orders.get(id);
    return this.#lock(id, async () => {
      this.#expire(order);
      if (!PAYABLE.has(order.status)) fail(409, `order_${order.status}`);
      let attempt = order.attempt?.status === 'live' ? order.attempt : null;
      if (attempt && attempt.gatewayId !== gatewayId) fail(409, 'attempt_in_progress');
      const credentials = this.#account(order, gatewayId) ?? fail(400, 'invalid_method');
      if (!attempt) {
        const reference = randomUUID();
        let started;
        try {
          started = await this.gateways.get(gatewayId).start({
            reference, amount: order.amount, currency: order.currency, decimals: order.decimals, credentials, returnUrl: this.returnUrl,
          });
        } catch (error) {
          // The customer never got a page, so nobody can have paid: safe to
          // forget this reference and start again with a new one.
          console.error(`start ${reference}: ${error.message}`);
          fail(424, 'gateway_unavailable');
        }
        attempt = { reference, orderId: id, gatewayId, accountId: credentials.accountId, transactionId: started.gatewayId, status: 'live', redirectUrl: started.redirectUrl, nextCheckAt: this.now() + FIRST_CHECK_MS };
        order.attempt = attempt;
        order.status = 'processing';
        this.attempts.set(reference, attempt);
      }
      return { redirectUrl: attempt.redirectUrl, returnUrl: this.returnUrl };
    });
  }

  // --- Gateway -------------------------------------------------------------

  /** A webhook is only a hint to ask the gateway; its content is not trusted. */
  async webhook(gatewayId, rawBody, headers) {
    const gateway = this.gateways.get(gatewayId) ?? fail(404, 'not_found');
    let attempt;
    try {
      attempt = this.attempts.get(gateway.webhookReference(rawBody));
      if (attempt?.gatewayId !== gatewayId) return; // not ours: nothing to do
      // Each account has its own key, so the payment says which one to use.
      gateway.verifyWebhook?.(rawBody, headers, this.#accountOf(attempt) ?? {});
    } catch {
      fail(400, 'invalid_webhook');
    }
    await this.settle(attempt.reference);
  }

  /** Asks the gateway about an attempt and applies the answer once. */
  async settle(reference) {
    const attempt = this.attempts.get(reference) ?? fail(404, 'not_found');
    const order = this.orders.get(attempt.orderId);
    return this.#lock(order.id, async () => {
      if (attempt.status === 'paid') return;
      const credentials = this.#accountOf(attempt);
      if (!credentials) throw new Error(`${order.miniAppId}: account ${attempt.accountId} is not configured any more`);
      const answer = await this.gateways.get(attempt.gatewayId).inquire({ reference, gatewayId: attempt.transactionId, credentials });
      if (answer.status === 'failed' && attempt.status === 'live') {
        attempt.status = 'failed';
        // An older attempt may have paid the order in the meantime.
        if (order.status === 'processing') {
          order.status = 'failed';
          this.#notify(order, 'payment.failed');
        }
      }
      if (answer.status !== 'paid') return;
      attempt.status = 'paid';
      const expected = answer.amount === order.amount && answer.currency === order.currency;
      if (!expected || ['paid', 'refunded'].includes(order.status)) {
        this.reviews.push({ orderId: order.id, reference, reason: expected ? 'paid_twice' : 'wrong_amount', answer });
        if (!expected && order.status !== 'paid') order.status = 'review';
        return;
      }
      order.attempt = attempt;
      order.status = 'paid';
      const fee = this.#fee(order, order.amount);
      this.ledger.post(reference, order.currency, order.settlement === 'platform'
        ? [[`clearing:${attempt.gatewayId}`, order.amount], [`payable:${order.miniAppId}`, fee - order.amount], ['revenue:fees', -fee]]
        : [[`receivable:${order.miniAppId}`, fee], ['revenue:fees', -fee]]);
      this.#notify(order, 'payment.paid');
    });
  }

  /**
   * Run on a timer: catches payments whose webhook never came. Not while the
   * customer is likely still paying: the app asks when they come back.
   */
  async reconcile() {
    for (const attempt of this.attempts.values()) {
      if (attempt.status !== 'live' || this.now() < attempt.nextCheckAt) continue;
      attempt.nextCheckAt = this.now() + NEXT_CHECK_MS;
      await this.settle(attempt.reference).catch((error) => console.error(`reconcile ${attempt.reference}: ${error.message}`));
    }
  }

  // --- Operator ------------------------------------------------------------

  /** Records money sent to a merchant (platform settlement). */
  recordPayout(miniAppId, amount, currency, gatewayId, idempotencyKey) {
    return this.#once('payout', idempotencyKey, [miniAppId, amount, currency, gatewayId], () => {
      if (!Number.isSafeInteger(amount) || amount <= 0) fail(400, 'invalid_amount');
      if (amount > this.ledger.owedToMerchant(miniAppId, currency)) fail(409, 'payout_too_large');
      const payout = { id: newId('out'), miniAppId, amount, currency };
      this.ledger.post(payout.id, currency, [[`payable:${miniAppId}`, amount], [`clearing:${gatewayId}`, -amount]]);
      return payout;
    });
  }

  /** Delivers queued events. Run on a timer; undelivered ones stay queued. */
  async flushEvents() {
    for (const item of [...this.outbox]) {
      const merchant = this.merchants.get(item.miniAppId);
      const body = JSON.stringify(item.event);
      const t = Math.floor(this.now() / 1000);
      try {
        await this.send(merchant.webhookUrl, { 'content-type': 'application/json', 'x-payment-signature': signEvent(merchant.webhookSecret, t, body) }, body);
        this.outbox = this.outbox.filter((queued) => queued !== item);
      } catch {
        item.failures = (item.failures ?? 0) + 1;
      }
    }
  }

  // --- Internals -----------------------------------------------------------

  #fee(order, amount) {
    return Number((BigInt(amount) * BigInt(order.feeBps)) / 10_000n);
  }

  #owner(order) {
    return order.settlement === 'platform' ? this.platform : this.merchants.get(order.miniAppId);
  }

  #accounts(order) {
    return this.#owner(order).accounts ?? {};
  }

  /** The account an attempt was paid with, even if it was replaced since. */
  #accountOf({ orderId, gatewayId, accountId }) {
    return allAccounts(this.#owner(this.orders.get(orderId)), gatewayId).find((a) => a.accountId === accountId);
  }

  /** The account a new payment would use. */
  #account(order, gatewayId) {
    const gateway = this.gateways.get(gatewayId);
    if (!gateway || gateway.supports?.(order) === false) return undefined;
    return Object.hasOwn(this.#accounts(order), gatewayId) ? this.#accounts(order)[gatewayId] : undefined;
  }

  #appView(order) {
    const merchant = this.merchants.get(order.miniAppId);
    const live = order.attempt?.status === 'live' ? order.attempt.gatewayId : null;
    return {
      id: order.id, miniAppId: order.miniAppId, status: order.status,
      // The name on the customer's statement: who actually gets the charge.
      payeeName: order.settlement === 'platform' ? this.platform.name : merchant.payeeName,
      description: order.description, amount: order.amount, currency: order.currency, decimals: order.decimals,
      methods: [...this.gateways.values()].filter((g) => this.#account(order, g.id) && (!live || g.id === live)).map((g) => ({ id: g.id, label: g.label })),
    };
  }

  #expire(order) {
    if (['open', 'failed'].includes(order.status) && this.now() > order.expiresAt) order.status = 'expired';
  }

  #notify(order, type) {
    this.outbox.push({
      miniAppId: order.miniAppId,
      event: { id: newId('evt'), type, paymentId: order.id, orderRef: order.orderRef, amount: order.amount, refunded: order.refunded, currency: order.currency, decimals: order.decimals },
    });
  }

  #once(scope, key, input, create) {
    if (typeof key !== 'string' || !key) fail(400, 'idempotency_key_required');
    if (key.length > MAX_ID) fail(400, 'idempotency_key_too_long');
    const mapKey = JSON.stringify([scope, key]);
    const fingerprint = JSON.stringify(input);
    const seen = this.idempotency.get(mapKey);
    if (seen && seen.fingerprint !== fingerprint) fail(409, 'idempotency_key_reused');
    if (seen) return seen.result;
    const result = create();
    this.idempotency.set(mapKey, { fingerprint, result });
    return result;
  }

  async #lock(id, run) {
    const turn = (this.locks.get(id) ?? Promise.resolve()).then(run);
    const settled = turn.catch(() => {});
    this.locks.set(id, settled);
    try {
      return await turn;
    } finally {
      if (this.locks.get(id) === settled) this.locks.delete(id);
    }
  }
}

function checkMerchant({ miniAppId, payeeName, apiKey, webhookSecret }, others) {
  for (const [name, value] of Object.entries({ apiKey, webhookSecret })) {
    if (typeof value !== 'string' || value.length < MIN_SECRET) throw new Error(`${miniAppId}: ${name} must have at least ${MIN_SECRET} characters`);
  }
  if (others.has(miniAppId)) throw new Error(`${miniAppId}: listed twice`);
  if ([...others.values()].some((m) => m.apiKey === apiKey)) throw new Error(`${miniAppId}: another merchant has the same apiKey`);
  if (typeof payeeName !== 'string' || !payeeName || HIDDEN.test(payeeName)) throw new Error(`${miniAppId}: bad payeeName`);
}

function allAccounts({ accounts = {}, retiredAccounts = {} }, gatewayId) {
  return [...(Object.hasOwn(accounts, gatewayId) ? [accounts[gatewayId]] : []), ...(retiredAccounts[gatewayId] ?? [])];
}

function checkAccounts(owner, config) {
  for (const gatewayId of new Set([...Object.keys(config.accounts ?? {}), ...Object.keys(config.retiredAccounts ?? {})])) {
    const ids = allAccounts(config, gatewayId).map((a) => a.accountId);
    if (ids.some((id) => typeof id !== 'string' || !id)) throw new Error(`${owner}: every ${gatewayId} account needs an accountId`);
    if (new Set(ids).size !== ids.length) throw new Error(`${owner}: ${gatewayId} accountIds must differ`);
  }
}

/** `t=<unix seconds>,v1=<hex HMAC-SHA256 of "<t>.<raw body>">` */
export function signEvent(secret, t, body) {
  return `t=${t},v1=${createHmac('sha256', secret).update(`${t}.${body}`).digest('hex')}`;
}

/** For the mini app's backend. Also ignore event ids you already handled. */
export function verifyEvent(secret, header, rawBody, { nowSeconds = Date.now() / 1000, toleranceSeconds = 300 } = {}) {
  const t = Number(/^t=(\d+),v1=/.exec(header ?? '')?.[1] ?? NaN);
  if (!(Math.abs(nowSeconds - t) <= toleranceSeconds)) return false;
  return sameSecret(header, signEvent(secret, t, rawBody));
}

async function httpSend(url, headers, body) {
  const res = await fetch(url, { method: 'POST', headers, body, redirect: 'error', signal: AbortSignal.timeout(10_000) });
  if (!res.ok) throw new Error(`webhook answered ${res.status}`);
}
