import 'package:flutter/widgets.dart';

/// What the payment sheet and page say. English and Arabic are built in;
/// extend one and pass it to `SuperAppPayments.install(strings: ...)` to add
/// a language or change a text.
class PaymentStrings {
  const PaymentStrings();

  String payTo(String payee) => 'To $payee';
  String get method => 'Payment method';
  String pay(String amount) => 'Pay $amount';
  String get processing => 'Processing…';
  String get close => 'Close';
  String get done => 'Done';
  String get open => 'Open';

  /// The payment page wants to continue in a bank or wallet app.
  String openAppQuestion(String site) => '$site wants to open another app';
  String get tryAgain => 'Try again';

  /// The sheet was opened for an order with a payment already running.
  String get resumeNote => 'You already started this payment. Continue it here.';

  /// The sheet was opened for an order whose last try was declined.
  String get failedNote => 'The last try didn’t go through.';

  String get paidTitle => 'Payment complete';
  String get pendingTitle => 'Waiting for confirmation';
  String get pendingMessage =>
      'This can take a few minutes. Please don’t pay again.';
  String get failedTitle => 'Payment didn’t go through';
  String get failedMessage =>
      'You can try again or choose another payment method.';
  String get errorTitle => 'Couldn’t start the payment';
  String get errorMessage => 'Please try again in a moment.';

  /// Shown after the amount. Null shows the currency code.
  String? currencySymbol(String currency) => null;
}

class PaymentStringsAr extends PaymentStrings {
  const PaymentStringsAr();

  @override
  String payTo(String payee) => 'إلى $payee';
  @override
  String get method => 'طريقة الدفع';
  @override
  String pay(String amount) => 'ادفع $amount';
  @override
  String get processing => 'جارٍ تنفيذ الدفع…';
  @override
  String get close => 'إغلاق';
  @override
  String get done => 'تم';
  @override
  String get open => 'فتح';
  @override
  String openAppQuestion(String site) => 'يريد $site فتح تطبيق آخر';
  @override
  String get tryAgain => 'حاول مرة أخرى';
  @override
  String get resumeNote => 'بدأت هذه الدفعة من قبل. أكملها من هنا.';
  @override
  String get failedNote => 'لم تنجح المحاولة السابقة.';
  @override
  String get paidTitle => 'تم الدفع';
  @override
  String get pendingTitle => 'بانتظار التأكيد';
  @override
  String get pendingMessage => 'قد يستغرق ذلك بضع دقائق. لا تدفع مرة أخرى.';
  @override
  String get failedTitle => 'لم تكتمل عملية الدفع';
  @override
  String get failedMessage => 'يمكنك المحاولة مرة أخرى أو اختيار طريقة أخرى.';
  @override
  String get errorTitle => 'تعذّر بدء الدفع';
  @override
  String get errorMessage => 'حاول مرة أخرى بعد قليل.';
  @override
  String? currencySymbol(String currency) => currency == 'IQD' ? 'د.ع' : null;
}

/// The strings for the locale of [context], from [custom] (by language code)
/// or the built-in ones.
PaymentStrings paymentStringsOf(
  BuildContext context,
  Map<String, PaymentStrings> custom,
) {
  final language = Localizations.maybeLocaleOf(context)?.languageCode;
  return custom[language] ??
      (language == 'ar' ? const PaymentStringsAr() : const PaymentStrings());
}
