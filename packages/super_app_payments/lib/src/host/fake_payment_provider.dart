import 'package:super_app_common/super_app_common.dart';

import 'payment_provider.dart';

/// Development only: orders in memory, no gateway page, no money. Every
/// payment ends as [outcome].
class FakePaymentProvider implements SuperAppPaymentProvider {
  FakePaymentProvider(
    Iterable<PaymentOrder> orders, {
    this.outcome = PaymentOrderStatus.paid,
  }) : _orders = {for (final order in orders) order.id: order};

  final Map<String, PaymentOrder> _orders;
  PaymentOrderStatus outcome;

  @override
  Future<PaymentOrder> load(PaymentGrant grant, String paymentId) async =>
      _orders[paymentId] ??
      (throw const ShellException(ShellErrorCode.failed, 'not_found'));

  @override
  Future<PaymentStart> start(
    PaymentGrant grant,
    PaymentOrder order,
    PaymentMethod method,
  ) async {
    _orders[order.id] = order.copyWith(status: outcome);
    return const PaymentStart.done();
  }
}
