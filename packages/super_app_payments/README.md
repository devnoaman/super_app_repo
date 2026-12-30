# super_app_payments

Payments for mini apps, whoever receives the money. A mini app never handles
money or amounts: its backend creates an order, and the mini app asks the
shell to pay that order by id.

```
mini app backend ── create order ──► payments backend ──► gateway
       │ paymentId                         ▲   │ page, status
mini app ── shell.requestPayment(id) ──► shell: sheet → gateway page → result
mini app backend ◄── signed payment.paid ──┘   (deliver the goods on this)
```

| Library | For |
|---|---|
| `package:super_app_payments/super_app_payments.dart` | Mini apps: `shell.requestPayment` |
| `package:super_app_payments/host.dart` | The super app: `SuperAppPayments.install` |
| [`tool/test_backends/payments_server`](../../tool/test_backends/payments_server) | Reference payments backend (test only) |

## Who receives the money

A setting per merchant in the payments backend. Mini apps and the super app
are the same for both, and you can mix them.

| `settlement` | Charged account | Commission | You take on |
|---|---|---|---|
| `direct` | The merchant's own gateway account | A debt you invoice | Each merchant registers with the gateway |
| `platform` | Yours | Kept from the payment | Payouts, refunds, disputes. Ask the gateway and a lawyer about Central Bank of Iraq licensing first |

The mode is copied to each order when it is created, so switching a merchant
later never moves an existing order. The sheet names whoever is charged.

## Mini app

```yaml
dependencies:
  super_app_payments: {path: ../../packages/super_app_payments}
```

```dart
final id = await myBackend.createOrder(cart);      // your server sets the amount
try {
  final result = await ShellService.instance.requestPayment(id);
  switch (result.status) {
    case PaymentResultStatus.paid:    showThanks();
    case PaymentResultStatus.pending: showWaiting();   // ask your backend
    case PaymentResultStatus.failed:  showTryAgain();  // the same id works
  }
} on ShellException catch (e) {
  if (e.isCancelled) return;
  showError(e.message);
}
```

Without Flutter: `invoke('requestPayment', {paymentId})` returns
`{paymentId, status}`. Add `payment` to the catalog's `required_permissions`.

- The result is for the screen only. Deliver when your backend gets
  `payment.paid` and `verifyEvent` accepts it.
- Never show "pay again" with a **new** order after `pending`.
- On start, ask your backend about open orders: the mini app may have been
  closed while the user paid.
- Don't send payments through the outbox.

Try it: `PAYMENTS=1 tool/dev_mini_app.sh`, or `PAYMENTS=zaincash` for ZainCash's
test environment, then the "Payment" card in the dev mini app.

## Super app

```dart
SuperAppPayments.install(
  provider: HttpPaymentProvider(
    baseUrl: Uri.parse('https://payments.example.com'),
    authHeaders: (grant, method, url) =>
        session.headersFor(grant.userId, method, url),
  ),
);
```

If your `MaterialApp` comes from `package:flutter/material.dart`, also add
`GlobalMaterialLocalizations.delegate` from `package:material_ui/material_ui.dart`
to its `localizationsDelegates`. Without it the sheet fails to open.

The sheet stays open for the whole payment: choose and confirm, wait, then the
result with "Try again" when it failed. It can't be closed while a payment runs.

`prompt:` replaces the sheet (call `details.pay(method)` from yours), `openPage:` the gateway page, and `strings:`
adds a language. `colors:` puts your own colour on the button that pays, in place of the shell's blue. For another backend, implement `SuperAppPaymentProvider`.
`FakePaymentProvider([...orders])` needs no server.

A bank or wallet app link opens outside the app, so the user comes back
themselves and closes the page; the shell then asks the backend.

## Before real money

- A production backend: a database with transactions, secrets in a vault, and
  your real session check instead of the test one.
- Your gateway, tested in its sandbox. The test backend has a ZainCash
  adapter; others need `start`, `inquire`, `refund`, `webhookReference`.
- On iOS, digital content used inside the app generally needs in-app purchase.
  Don't give `payment` to those mini apps.
