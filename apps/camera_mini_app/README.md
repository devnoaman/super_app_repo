# camera_mini_app

The example mini app: one card or button for each thing a mini app can ask the
Super App for. Run it inside the host, `apps/super_app_mobile`, where it is
listed as **Dev mini app**:

```sh
tool/dev_mini_app.sh
```

or in VS Code, **Mini app + Host**.

## Payment card

It needs the test payments server and a host started with `PAYMENTS_URL`. These
start everything:

| From | Fake gateway | ZainCash test environment |
|---|---|---|
| Terminal | `PAYMENTS=1 tool/dev_mini_app.sh` | `PAYMENTS=zaincash tool/dev_mini_app.sh` |
| VS Code | **Mini app + Host + Payments**, then pick it | the same |

- **Pay the shop**: the shop's own gateway account is charged (`direct`).
- **Pay the platform**: the Super App's account is charged, and it owes the shop
  its share (`platform`).

| File | Shows |
|---|---|
| `lib/main.dart`, `_PaymentCard` | `shell.requestPayment`, and paying the same order again after a failure |
| `lib/demo_shop_api.dart` | Asking your own backend for the order and its real status |

ZainCash test wallets and the server's rules:
[payments_server](../../tool/test_backends/payments_server/README.md). The package:
[super_app_payments](../../packages/super_app_payments/README.md).
