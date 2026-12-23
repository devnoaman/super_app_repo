## 0.0.1

* `shell.requestPayment(paymentId)` for mini apps (`payment` permission).
* `SuperAppPayments.install` for hosts: payment sheet (confirm,
  progress, result), gateway page.
* `HttpPaymentProvider` for the API in `tool/test_backends/payments_server`,
  and `FakePaymentProvider` for development.
