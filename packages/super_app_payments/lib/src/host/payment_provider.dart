import 'package:super_app_manager/super_app_manager.dart';

/// Who is asking and who pays. Both come from the host, never from the
/// mini app's request.
class PaymentGrant {
  const PaymentGrant({required this.miniApp, required this.userId});

  final MiniAppEntity miniApp;
  final String userId;
}

enum PaymentOrderStatus {
  open,

  /// The last try was declined. Can be paid again.
  failed,

  /// A gateway page was opened and its result isn't known yet. Paying again
  /// continues the same gateway transaction.
  processing,
  paid,
  refunded,
  expired,

  /// Money arrived but needs a person (wrong amount). Also used for any
  /// status this version doesn't know.
  review;

  bool get isPayable => switch (this) {
    open || failed || processing => true,
    paid || refunded || expired || review => false,
  };
}

/// A way to pay, as the backend offers it for this order.
class PaymentMethod {
  const PaymentMethod({required this.id, required this.label});

  final String id;
  final String label;
}

/// An order as the payments backend knows it. Who receives the money
/// (the mini app's own gateway account, or the platform's) is decided there;
/// here it only shows as [payeeName].
class PaymentOrder {
  const PaymentOrder({
    required this.id,
    required this.miniAppId,
    required this.status,
    required this.payeeName,
    required this.amount,
    required this.currency,
    required this.decimals,
    required this.methods,
    this.description = '',
  });

  final String id;
  final String miniAppId;
  final PaymentOrderStatus status;

  /// Whose gateway account is charged.
  final String payeeName;
  final String description;

  /// In the smallest unit, with [decimals] digits after the point:
  /// 10000 with 0 decimals is 10,000 and 1050 with 2 is 10.50. Sent by the
  /// backend because ISO says 3 decimals for IQD while gateways use none.
  final int amount;
  final String currency;
  final int decimals;
  final List<PaymentMethod> methods;

  PaymentOrder copyWith({PaymentOrderStatus? status}) => PaymentOrder(
    id: id,
    miniAppId: miniAppId,
    status: status ?? this.status,
    payeeName: payeeName,
    description: description,
    amount: amount,
    currency: currency,
    decimals: decimals,
    methods: methods,
  );

  factory PaymentOrder.fromJson(Object? json) {
    final map = json as Map;
    final amount = map['amount'] as int;
    final decimals = map['decimals'] as int;
    if (amount <= 0 || decimals < 0 || decimals > 3) {
      throw FormatException('Bad amount: $amount ($decimals decimals)');
    }
    return PaymentOrder(
      id: map['id'] as String,
      miniAppId: map['miniAppId'] as String,
      status:
          PaymentOrderStatus.values.asNameMap()[map['status']] ??
          PaymentOrderStatus.review,
      payeeName: _plain(map['payeeName'] as String),
      description: _plain(map['description'] as String? ?? ''),
      amount: amount,
      currency: map['currency'] as String,
      decimals: decimals,
      methods: [
        for (final m in map['methods'] as List)
          PaymentMethod(
            id: (m as Map)['id'] as String,
            label: m['label'] as String,
          ),
      ],
    );
  }
}

/// Without line breaks, control characters and the ones that reorder text,
/// which could make a name or description read as something else.
String _plain(String text) => text
    .replaceAll(RegExp(r'[\u0000-\u001F\u007F-\u009F\u2028\u2029]+'), ' ')
    .replaceAll(RegExp(r'[\u202A-\u202E\u2066-\u2069]'), '')
    .trim();

/// What to do after the user chose a method.
class PaymentStart {
  /// Open [page]; the gateway sends the user to [returnUrl] when done.
  const PaymentStart.page(Uri this.page, Uri this.returnUrl);

  /// Nothing to open: the backend already did everything it can.
  const PaymentStart.done() : page = null, returnUrl = null;

  final Uri? page;
  final Uri? returnUrl;
}

/// The host's link to its payments backend. [HttpPaymentProvider] speaks the
/// API of `tool/test_backends/payments_server`; implement this for another.
///
/// Throw a [ShellException] when the backend **refused**. Let any other
/// error through when the answer was **lost**: the shell then reports
/// `pending`, because the customer may have been charged.
abstract class SuperAppPaymentProvider {
  /// The order as it is now, asking the gateway if a payment is running.
  Future<PaymentOrder> load(PaymentGrant grant, String paymentId);

  /// Starts paying. Must continue a running gateway transaction, not open a
  /// second one.
  Future<PaymentStart> start(
    PaymentGrant grant,
    PaymentOrder order,
    PaymentMethod method,
  );
}
