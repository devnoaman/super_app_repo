import 'package:super_app_bridge/super_app_bridge.dart';

import 'payment_contract.dart';

extension ShellPayments on ShellService {
  /// Shows the shell's payment sheet for an order your backend created.
  /// Needs the `payment` permission.
  ///
  /// Throws `ShellException`: `e.isCancelled` when the user closed the sheet
  /// before paying, `unknownCapability` when this super app has no payments.
  ///
  /// The mini app can be closed while the user pays, and then nothing is
  /// returned. Check open orders with your backend on start.
  Future<PaymentResult> requestPayment(String paymentId) =>
      invoke(PaymentCapabilities.requestPayment, paymentId);
}
