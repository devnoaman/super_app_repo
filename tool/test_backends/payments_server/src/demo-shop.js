// Plays the mini app's own backend, for the "Payment" card in
// apps/camera_mini_app. In a real shop this is a separate server that holds
// the merchant key, knows the user from its own session, and sets the price.

const PRICE = 1000;
const isLocal = (host) => /^(localhost|127\.0\.0\.1)(:\d+)?$/.test(host ?? '');
const hostOf = (origin) => /^http:\/\/(.+)$/.exec(origin)?.[1];

/** `publicHost`: accepted besides localhost, for a tunnel. */
export function demoShopHandler({ payments, miniAppId, next, publicHost }) {
  let count = 0;
  return async (req, res) => {
    // Web pages the developer has open can reach this server too: refuse a
    // site whose name was pointed at 127.0.0.1, and other sites' requests.
    const { host, origin } = req.headers;
    const foreign = !isLocal(host) && host !== publicHost;
    const url = new URL(req.url, 'http://localhost');
    const isShop = url.pathname.startsWith('/demo-shop/');
    if (foreign || (isShop && origin && !isLocal(hostOf(origin)))) {
      res.writeHead(403, { 'content-type': 'application/json' });
      return res.end('{"error":"forbidden"}');
    }
    if (!isShop) return next(req, res);
    const headers = { 'content-type': 'application/json', 'cache-control': 'no-store', vary: 'origin' };
    if (origin) {
      headers['access-control-allow-origin'] = origin;
      headers['access-control-allow-headers'] = 'content-type';
    }
    const reply = (status, body) => {
      res.writeHead(status, headers);
      res.end(body && JSON.stringify(body));
    };
    if (req.method === 'OPTIONS') return reply(204);
    const merchant = payments.merchants.get(miniAppId);
    try {
      if (req.method === 'POST' && url.pathname === '/demo-shop/orders') {
        const settlement = url.searchParams.get('settlement');
        if (!['direct', 'platform'].includes(settlement)) return reply(400, { error: 'invalid_settlement' });
        // Only a demo switches per order; the order copies the mode.
        merchant.settlement = settlement;
        const ref = `demo-${++count}`;
        const order = payments.createOrder(merchant, {
          amount: PRICE, currency: 'IQD', decimals: 0, orderRef: ref,
          userId: url.searchParams.get('user'), description: `Demo order (${settlement})`,
        }, ref);
        return reply(201, { paymentId: order.id });
      }
      if (req.method === 'GET' && url.pathname === '/demo-shop/paid') {
        // Newest first, for `npm run check:refund`.
        return reply(200, [...payments.orders.values()].reverse()
          .filter((o) => o.miniAppId === miniAppId && o.status === 'paid')
          .map((o) => ({ id: o.id, gateway: o.attempt.gatewayId, amount: o.amount, refunded: o.refunded })));
      }
      const id = /^\/demo-shop\/orders\/([\w-]+)$/.exec(url.pathname)?.[1];
      if (req.method === 'GET' && id) {
        const order = payments.orderOf(merchant, id);
        if (order.attempt?.status === 'live') await payments.settle(order.attempt.reference).catch(() => {});
        return reply(200, {
          status: order.status,
          platformOwesShop: payments.ledger.owedToMerchant(miniAppId, order.currency),
          shopOwesPlatform: payments.ledger.owedByMerchant(miniAppId, order.currency),
        });
      }
      return reply(404, { error: 'not_found' });
    } catch (error) {
      return reply(error.status ?? 500, { error: error.code ?? 'server_error' });
    }
  };
}
