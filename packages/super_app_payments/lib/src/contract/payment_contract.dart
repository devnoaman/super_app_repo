import 'package:super_app_common/super_app_common.dart';

enum PaymentResultStatus {
  /// The payments backend confirmed it with the gateway.
  paid,

  /// Not known yet: the gateway is still working, the answer was lost, or
  /// the user left its page. Ask your own backend; don't ask to pay again
  /// for a new order.
  pending,

  /// Declined. The same payment id can be tried again.
  failed,
}

/// What the shell tells the mini app. Use it to update the screen only:
/// deliver the goods when your **backend** gets the signed `payment.paid`
/// event, because anything in a web page can be changed by its user.
class PaymentResult {
  const PaymentResult({required this.paymentId, required this.status});

  final String paymentId;
  final PaymentResultStatus status;

  bool get isPaid => status == PaymentResultStatus.paid;

  Map<String, Object?> toJson() => {
    'paymentId': paymentId,
    'status': status.name,
  };

  factory PaymentResult.fromJson(Object? json) {
    final map = json as Map;
    return PaymentResult(
      paymentId: map['paymentId'] as String,
      // A newer host may know more statuses; none of them means paid.
      status:
          PaymentResultStatus.values.asNameMap()[map['status']] ??
          PaymentResultStatus.pending,
    );
  }
}

abstract final class PaymentCapabilities {
  /// Goes in the catalog's `required_permissions`.
  static const permission = 'payment';

  /// Pays the order with this id, created by the mini app's backend. The
  /// amount is never part of the request.
  static final requestPayment = ShellCapability<String, PaymentResult>(
    name: 'requestPayment',
    permission: permission,
    encodeRequest: (paymentId) => {'paymentId': paymentId},
    decodeRequest: (json) {
      final id = json is Map ? json['paymentId'] : null;
      return id is String ? id : '';
    },
    encodeResult: (result) => result.toJson(),
    decodeResult: PaymentResult.fromJson,
  );
}
