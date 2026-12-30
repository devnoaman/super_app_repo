import 'package:flutter/widgets.dart';
import 'package:super_app_manager/super_app_manager.dart';

import '../contract/payment_contract.dart';
import 'payment_colors.dart';
import 'payment_page.dart';
import 'payment_provider.dart';
import 'payment_sheet.dart';
import 'payment_strings.dart';
import 'request_payment_handler.dart';

/// What the payment sheet shows and can do.
class PaymentDetails {
  const PaymentDetails({
    required this.miniApp,
    required this.order,
    required this.pay,
  });

  final MiniAppEntity miniApp;
  final PaymentOrder order;

  /// Pays with a method: opens the gateway, then waits for the result. Can
  /// be called again after a failure; a call while one is running joins it.
  /// Throws a `ShellException` when the payment could not be started.
  final Future<PaymentResult> Function(PaymentMethod method) pay;
}

/// Shows the order, calls [PaymentDetails.pay] when the user agrees, and
/// completes once its UI is closed. The mini app gets the result of the last
/// `pay`, or `cancelled` if there was none. Always show the payee and the
/// amount.
typedef PaymentPrompt =
    Future<void> Function(BuildContext context, PaymentDetails details);

/// Opens the gateway's page and completes when the user is back, whatever
/// the result: the shell asks the backend afterwards.
typedef PaymentPageOpener =
    Future<void> Function(BuildContext context, Uri page, Uri returnUrl);

/// Host-side setup, once before `runApp`:
///
/// ```dart
/// SuperAppPayments.install(
///   provider: HttpPaymentProvider(baseUrl: ..., authHeaders: ...),
/// );
/// ```
abstract final class SuperAppPayments {
  static void install({
    required SuperAppPaymentProvider provider,

    /// Replaces the built-in payment sheet.
    PaymentPrompt? prompt,

    /// Replaces the built-in gateway page.
    PaymentPageOpener? openPage,

    /// Languages to add or change, by language code.
    Map<String, PaymentStrings> strings = const {},

    /// The host's colours, for the theme it is in as the sheet opens. The
    /// shell's blue when left out.
    PaymentColors Function(BuildContext context)? colors,
    CapabilityRegistry? registry,
  }) {
    (registry ?? CapabilityRegistry.instance).register(
      RequestPaymentHandler(
        provider: provider,
        prompt:
            prompt ??
            (context, details) => showPaymentSheet(
              context,
              details: details,
              strings: paymentStringsOf(context, strings),
              colors: colors?.call(context) ?? const PaymentColors(),
            ),
        openPage:
            openPage ??
            (context, page, returnUrl) => openPaymentPage(
              context,
              page: page,
              returnUrl: returnUrl,
              strings: paymentStringsOf(context, strings),
              colors: colors?.call(context) ?? const PaymentColors(),
            ),
      ),
    );
  }
}
