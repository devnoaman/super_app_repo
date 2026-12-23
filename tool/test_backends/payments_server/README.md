# payments_server (TEST ONLY)

Reference payments backend for `packages/super_app_payments`. No dependencies,
everything in memory, a fake gateway and ZainCash's test one, and a login
anyone can fake
(`Bearer test-user:<id>`), so it listens on this machine only.

`npm start` (port 8083, `PORT` and `PUBLIC_URL` to change), `npm test`.

| File | What |
|---|---|
| `src/payments.js` | Orders, attempts, refunds, payouts, signed events. Settlement per merchant: `direct` or `platform` |
| `src/ledger.js` | Double-entry ledger: what you owe merchants, and what they owe you |
| `src/fake-gateway.js` | The adapter interface, with a test page |
| `src/zaincash-gateway.js` | ZainCash Payment Gateway v2 |
| `src/qicard-gateway.js` | QiCard, cards on their hosted page |
| `src/demo-shop.js` | Plays the mini app's backend for the "Payment" card in `apps/camera_mini_app` |
| `src/server.js` | HTTP API |

```sh
# A mini app backend creates an order (test-key-direct-0000 or test-key-platform-0000)
curl -s localhost:8083/v1/payments -H 'authorization: Bearer test-key-platform-0000' \
  -H 'idempotency-key: order-1' \
  -d '{"amount":10000,"currency":"IQD","decimals":0,"orderRef":"1","userId":"u1"}'
```

| Caller | Request |
|---|---|
| Mini app backend | `POST /v1/payments`, `GET /v1/payments/:id`, `POST /v1/payments/:id/refunds` (`{amount}`). POSTs need `Idempotency-Key` |
| Super app | `GET /v1/app/payments/:id`, `POST /v1/app/payments/:id/attempts` (`{method}`) |
| Gateway | `POST /v1/webhooks/:gateway` |

`userId` is the user's id from single sign-on. It must be the same user who is
signed in to the super app, or the order is not found.

## A shop's own accounts

With `settlement: 'direct'` each shop has its own login per gateway:

```js
accounts: { zaincash: { accountId: 'shop-zc-1', clientId, clientSecret, apiKey } },
```

ZainCash's `apiKey` checks that shop's webhooks. Each merchant's own `apiKey` and
`webhookSecret` need at least 16 characters (`openssl rand -hex 32`). To replace an account, move the old
one to `retiredAccounts: { zaincash: [{ accountId: 'shop-zc-1', ... }] }` and give the
new one another `accountId`. Every payment remembers its account, so older ones are
still checked and refunded there. If it's gone, the refund stops with `account_missing`.

## ZainCash test environment

`npm run check:zaincash` first: it opens a test transaction and shows what comes
back. Then `npm run start:zaincash`, or `PAYMENTS=zaincash tool/dev_mini_app.sh`.

`zaincash-uat.env` holds the test merchant ZainCash publishes in
[its docs](https://docs.zaincash.iq) (Test Credentials). The same section has the
customer test wallets, all with PIN `1111` and OTP `111111`. On 23 Dec 2026
`9647829744464` paid; `9647829744432` failed with `ZC-7354`, and `9647802999569`
with "Request Already In Progress". They are shared, so try another when one fails.

- It has one test merchant, so both settlement modes charge the same account.
  The ledger still differs.
- It sends no webhooks; the status comes from `inquire`: when the user is
  back in the app, else after 2 minutes and then every minute.
- The page returns to `https://example.com/payment-return`, which the app
  intercepts. Set `RETURN_URL` to change it.
- ZainCash doesn't recognise a repeated refund. The adapter sends our refund id as
  the `reason` and looks it up before trying again.

## QiCard sandbox

`npm run check:qicard`, then `npm run start:qicard` (or `start:all` with ZainCash),
or `PAYMENTS=qicard tool/dev_mini_app.sh` (or `PAYMENTS=all`).

`qicard-uat.env` holds the merchant from [Qi's sandbox page](https://developers-gate.qi.iq/docs/api-auth/sandbox-test).
Test card: `5213720304238582`, CVV `642`, expiry `01/32`, 3-D Secure code `123123`.

- "Pay with SuperQi" is documented for Qi's mobile SDK only.
- Qi doesn't say what a repeated refund `requestId` does, so a refused retry stays
  `pending` for a person to check.

## Refunds

Pay from the demo card, then `npm run check:refund`. It refunds the last paid order
in two parts, whichever gateway it used; `npm run check:refund -- full` does it in one.

ZainCash's test environment, 23 Dec 2026: two partial refunds on one payment work.

QiCard's sandbox, 23 Dec 2026: a full refund works, and so does one partial refund.
A second refund on the same payment answers `FAILED` without a reason (3 of 3 tries
on 2 payments), though Qi's docs allow several. Ask Qi before offering it.

Rules worth keeping in a real one:

1. Only the gateway's own answer (`inquire`) marks an order paid. A webhook
   just triggers that question.
2. One live gateway attempt per order.
3. Wrong amounts and second payments go to `reviews` for a person.
4. `reconcile()` on a timer finds payments whose webhook never came.
