// HTTP API over Payments. `authenticateUser(req)` returns the signed-in
// user's id, or null; plug the super app's real session check in there.

import { PaymentError } from './payments.js';

const MAX_BODY = 64 * 1024;

export function paymentsHandler({ payments, authenticateUser, fakeGateway = null }) {
  const bearer = (req) => /^Bearer (.+)$/.exec(req.headers.authorization ?? '')?.[1] ?? '';
  const merchant = (req) => payments.merchantByKey(bearer(req));
  const user = async (req) => {
    const id = await authenticateUser(req);
    if (!id) throw new PaymentError(401, 'unauthorized');
    return id;
  };
  const orderView = ({ id, status, orderRef, amount, refunded, currency, decimals }) => ({ id, status, orderRef, amount, refunded, currency, decimals });

  const routes = [
    // Mini app backends
    ['POST', /^\/v1\/payments$/, async (req) => {
      const m = merchant(req);
      return [201, orderView(payments.createOrder(m, await json(req), req.headers['idempotency-key']))];
    }],
    ['GET', /^\/v1\/payments\/([\w-]+)$/, async (req, id) => [200, orderView(payments.orderOf(merchant(req), id))]],
    ['POST', /^\/v1\/payments\/([\w-]+)\/refunds$/, async (req, id) => {
      const m = merchant(req);
      const { id: refundId, amount, status, reason } = await payments.refund(m, id, (await json(req)).amount, req.headers['idempotency-key']);
      return [201, { id: refundId, amount, status, reason }];
    }],
    // The super app
    ['GET', /^\/v1\/app\/payments\/([\w-]+)$/, async (req, id) => [200, await payments.forUser(await user(req), id)]],
    ['POST', /^\/v1\/app\/payments\/([\w-]+)\/attempts$/, async (req, id) => {
      const u = await user(req);
      return [200, await payments.startAttempt(u, id, (await json(req)).method)];
    }],
    // Gateways
    ['POST', /^\/v1\/webhooks\/([\w-]+)$/, async (req, gateway) => {
      await payments.webhook(gateway, await text(req), req.headers);
      return [200, {}];
    }],
    ['GET', /^\/v1\/return$/, async () => [200, '<!doctype html><title>Payment</title><p>You can go back to the app.</p>']],
  ];
  if (fakeGateway) {
    routes.push(
      ['GET', /^\/fake-gateway\/([\w-]+)$/, async (_, ref) => {
        const tx = fakeGateway.transactions.get(ref);
        if (!tx) throw new PaymentError(404, 'not_found');
        return [200, `<!doctype html><meta name="viewport" content="width=device-width"><title>Test gateway</title><h1>Test gateway</h1><p>${tx.amount} ${tx.currency}</p><form method="post"><button name="status" value="paid">Pay</button> <button name="status" value="failed">Decline</button></form>`];
      }],
      ['POST', /^\/fake-gateway\/([\w-]+)$/, async (req, ref) => {
        const status = new URLSearchParams(await text(req)).get('status');
        const tx = fakeGateway.transactions.get(ref);
        if (!tx || !['paid', 'failed'].includes(status)) throw new PaymentError(400, 'invalid');
        if (tx.status === 'pending') fakeGateway.decide(ref, status);
        await payments.webhook(fakeGateway.id, JSON.stringify({ reference: ref }), {});
        return [303, '', { location: tx.returnUrl }];
      }],
    );
  }

  return async (req, res) => {
    let answer;
    try {
      const path = new URL(req.url, 'http://localhost').pathname;
      const route = routes.find(([method, pattern]) => method === req.method && pattern.test(path));
      if (!route) throw new PaymentError(404, 'not_found');
      answer = await route[2](req, ...route[1].exec(path).slice(1));
    } catch (error) {
      if (!(error instanceof PaymentError)) console.error(error);
      answer = error instanceof PaymentError ? [error.status, { error: error.code }] : [500, { error: 'server_error' }];
    }
    const [status, body, headers = {}] = answer;
    const html = typeof body === 'string';
    res.writeHead(status, { 'content-type': html ? 'text/html; charset=utf-8' : 'application/json', 'cache-control': 'no-store', ...headers });
    res.end(html ? body : JSON.stringify(body));
  };
}

async function text(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BODY) throw new PaymentError(413, 'too_large');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString('utf8');
}

async function json(req) {
  try {
    const value = JSON.parse(await text(req));
    if (value && typeof value === 'object') return value;
  } catch (error) {
    if (error instanceof PaymentError) throw error;
  }
  throw new PaymentError(400, 'invalid_json');
}
