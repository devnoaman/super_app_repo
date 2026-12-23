// Refunds a paid demo order in two parts, through the running test server:
//   npm run check:refund               (the last paid order)
//   npm run check:refund -- full       (all of it, in one refund)
//   npm run check:refund -- pay_...    (this order; `full` works here too)
// Also checks that a repeated request and a too large one refund nothing.

import { randomUUID } from 'node:crypto';

const args = process.argv.slice(2);
const full = args.includes('full');
let id = args.find((arg) => arg !== 'full');
const base = process.env.PAYMENTS_API ?? 'http://localhost:8083';
if (id && !/^pay_[0-9a-f]+$/.test(id)) stop('Usage: npm run check:refund [-- pay_...] [full]');
if (!['localhost', '127.0.0.1'].includes(new URL(base).hostname)) stop('Local test server only');

const FIRST = 400;

async function call(method, path, key, body) {
  const res = await fetch(base + path, {
    method,
    headers: { authorization: 'Bearer test-key-demo-0000', ...(key && { 'idempotency-key': key }) },
    body: body && JSON.stringify(body),
  }).catch(() => stop(`No server at ${base}. Start it first.`));
  return { http: res.status, ...(await res.json()) };
}
const order = () => call('GET', `/v1/payments/${id}`);
const refund = (amount, key) => call('POST', `/v1/payments/${id}/refunds`, key, { amount });

function stop(message) {
  console.error(message);
  process.exit(1);
}
function expect(name, good, got) {
  console.log(`${good ? 'OK    ' : 'FAILED'} ${name}`);
  if (!good) stop(`       got ${JSON.stringify(got)}\n       The server's log says why.`);
}

const paid = await fetch(`${base}/demo-shop/paid`).then((r) => (r.ok ? r.json() : stop('This server is an older version. Restart it, then pay again.')), () => stop(`No server at ${base}. Start it first.`));
const NONE = 'The server forgets orders when it restarts, so pay once more in the app.';
if (!id) {
  id = paid[0]?.id ?? stop(`No paid order on this server. ${NONE}`);
}
const chosen = paid.find((o) => o.id === id);
if (chosen) console.log(`${id}: ${chosen.amount} by ${chosen.gateway}, ${chosen.refunded} refunded\n`);
const before = await order();
if (before.http === 404) stop(`This server doesn't know ${id}. ${paid.length ? 'Leave the id out to use the last paid order.' : NONE}`);
if (before.status === 'paid' && before.refunded > 0) {
  // An earlier run stopped half way: only the rest is left to try.
  const left = before.amount - before.refunded;
  const rest = await refund(left, randomUUID());
  expect(`refund the remaining ${left}`, rest.status === 'done', rest);
  process.exit();
}
if (before.status !== 'paid' || before.refunded !== 0) stop(`The order must be paid and not refunded. It is ${before.status}, ${before.refunded} refunded.`);
if (full) {
  const all = await refund(before.amount, randomUUID());
  expect(`refund all ${before.amount} at once`, all.status === 'done', all);
  process.exit();
}
if (before.amount <= FIRST) stop(`The order must be more than ${FIRST}.`);

const key = randomUUID();
const first = await refund(FIRST, key);
expect(`refund ${FIRST}`, first.status === 'done', first);
const again = await refund(FIRST, key);
const afterAgain = await order();
expect('the same request again refunds nothing', again.id === first.id && afterAgain.refunded === FIRST, { again, afterAgain });
const tooMuch = await refund(before.amount, randomUUID());
expect('more than what is left is refused', tooMuch.error === 'refund_too_large', tooMuch);
const rest = await refund(before.amount - FIRST, randomUUID());
expect(`refund the other ${before.amount - FIRST}`, rest.status === 'done', rest);
const after = await order();
expect('the order is refunded', after.status === 'refunded' && after.refunded === before.amount, after);
console.log('\nAll good.');
