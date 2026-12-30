## Unreleased

* `SuperAppPayments.install(colors: ...)`: the host's colours (`PaymentColors`)
  for the sheet and the progress line over the gateway's page. Without it they
  stay the shell's blue.

## 0.0.1

* `shell.requestPayment(paymentId)` for mini apps (`payment` permission).
* `SuperAppPayments.install` for hosts: payment sheet (confirm,
  progress, result), gateway page.
* `HttpPaymentProvider` for the API in `tool/test_backends/payments_server`,
  and `FakePaymentProvider` for development.
* `HttpPaymentProvider` needs https (http only in debug). The gateway page asks
  before opening another app and can't open the super app's own links. Hidden
  and text-reordering characters are removed from names and descriptions.
