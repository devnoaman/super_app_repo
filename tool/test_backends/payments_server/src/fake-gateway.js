// A gateway with a hosted page, like the real ones. A real adapter
// implements the same methods: start, inquire, refund, webhookReference.

export class FakeGateway {
  constructor({ id = 'fake', label = 'Test wallet', publicUrl = 'http://localhost:8083' } = {}) {
    Object.assign(this, { id, label, publicUrl });
    this.transactions = new Map(); // reference -> transaction
    this.refunds = new Map(); // idempotency key -> refund
  }

  /** Opens a transaction. Must be idempotent per `reference`. */
  async start({ reference, amount, currency, credentials, returnUrl }) {
    if (!this.transactions.has(reference)) {
      this.transactions.set(reference, {
        reference, amount, currency, returnUrl, status: 'pending', paidTo: credentials.accountId,
      });
    }
    // gatewayId: the gateway's own transaction id, for later calls.
    return { redirectUrl: `${this.publicUrl}/fake-gateway/${reference}`, gatewayId: reference };
  }

  /** The gateway's own answer: the only thing that marks an order paid. */
  async inquire({ reference }) {
    const tx = this.transactions.get(reference);
    return tx ? { status: tx.status, amount: tx.amount, currency: tx.currency } : { status: 'pending' };
  }

  /** Must not pay twice for one `idempotencyKey`. */
  async refund({ reference, amount, idempotencyKey, credentials }) {
    if (!this.refunds.has(idempotencyKey)) this.refunds.set(idempotencyKey, { reference, amount, from: credentials.accountId });
  }

  /**
   * Which transaction a webhook claims to be about, not checked yet. A real
   * gateway adds verifyWebhook(rawBody, headers, credentials), which throws.
   */
  webhookReference(rawBody) {
    return JSON.parse(rawBody).reference;
  }

  /** Test helper: what the customer does on the hosted page. */
  decide(reference, status) {
    this.transactions.get(reference).status = status;
  }
}
