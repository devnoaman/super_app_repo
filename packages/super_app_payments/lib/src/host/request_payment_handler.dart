import 'package:flutter/foundation.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';

import '../contract/payment_contract.dart';
import 'payment_provider.dart';
import 'super_app_payments.dart';

/// Our ids only, so an id can't change the path of a backend request.
final _paymentId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

/// Runs one payment: load, confirm, open the gateway, ask for the result.
///
/// Once the gateway may have been reached, a lost answer is `pending` and
/// never an error, so no mini app offers to pay twice.
class RequestPaymentHandler extends CapabilityHandler<String, PaymentResult> {
  RequestPaymentHandler({
    required this.provider,
    required this.prompt,
    required this.openPage,
    this.resultDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 3),
    ],
  });

  final SuperAppPaymentProvider provider;
  final PaymentPrompt prompt;
  final PaymentPageOpener openPage;

  /// Waits between the checks while the gateway is still working.
  final List<Duration> resultDelays;

  bool _busy = false;

  @override
  ShellCapability<String, PaymentResult> get capability =>
      PaymentCapabilities.requestPayment;

  @override
  Future<PaymentResult?> handle(ShellContext ctx, String paymentId) async {
    if (!_paymentId.hasMatch(paymentId)) {
      throw const ShellException(ShellErrorCode.invalidRequest, 'paymentId');
    }
    final app = ctx.miniApp;
    if (app == null) {
      throw const ShellException(
        ShellErrorCode.notSupported,
        'Payments are only available inside the Super App',
      );
    }
    final userId = ctx.config?.userId ?? '';
    if (userId.isEmpty) {
      throw const ShellException(
        ShellErrorCode.unauthenticated,
        'No user is signed in',
      );
    }
    // requireContext, not openContext: a payment sheet must not wait and
    // appear when the user opens the mini app some time later.
    ctx.requireContext;
    if (_busy) {
      throw const ShellException(
        ShellErrorCode.failed,
        'Another payment is open',
      );
    }
    _busy = true;
    try {
      if (!SuperAppConnectivity.isOnline.value &&
          !await SuperAppConnectivity.check()) {
        throw const ShellException(ShellErrorCode.failed, 'offline');
      }
      return await _pay(ctx, PaymentGrant(miniApp: app, userId: userId), paymentId);
    } finally {
      _busy = false;
    }
  }

  Future<PaymentResult?> _pay(
    ShellContext ctx,
    PaymentGrant grant,
    String paymentId,
  ) async {
    final order = await provider.load(grant, paymentId);
    if (order.id != paymentId || order.miniAppId != grant.miniApp.id) {
      throw const ShellException(
        ShellErrorCode.permissionDenied,
        'This payment belongs to another mini app',
      );
    }
    if (!order.status.isPayable) return _closedResult(order);
    if (order.methods.isEmpty) {
      throw const ShellException(
        ShellErrorCode.notSupported,
        'No payment method is available for this order',
      );
    }
    _checkSameUser(ctx, grant);

    Future<PaymentResult>? last;
    var running = false;
    await prompt(
      ctx.requireContext,
      PaymentDetails(
        miniApp: grant.miniApp,
        order: order,
        pay: (method) {
          if (running) return last!;
          running = true;
          final attempt = _attempt(
            ctx,
            grant,
            order,
            method,
          ).whenComplete(() => running = false);
          // Errors reach the prompt and the mini app; neither has to listen
          // before the other.
          return last = attempt..ignore();
        },
      ),
    );
    // Null: closed without paying. Otherwise what happened, even if the
    // sheet went away before it was known.
    return last;
  }

  /// One tap on "Pay".
  Future<PaymentResult> _attempt(
    ShellContext ctx,
    PaymentGrant grant,
    PaymentOrder order,
    PaymentMethod method,
  ) async {
    _checkSameUser(ctx, grant);
    final paymentId = order.id;

    final PaymentStart started;
    try {
      started = await provider.start(grant, order, method);
    } on ShellException {
      // Refused, perhaps because it was just paid on another device.
      final now = await _loadOrNull(grant, paymentId);
      if (now != null && now.status == PaymentOrderStatus.paid) {
        return _result(now);
      }
      rethrow;
    } catch (error) {
      debugPrint('super_app_payments: start failed: $error');
      return _pending(paymentId);
    }

    final page = started.page;
    if (page != null) {
      try {
        await openPage(ctx.requireContext, page, started.returnUrl!);
      } catch (error) {
        // The page may have been used already; let the backend decide.
        debugPrint('super_app_payments: page failed: $error');
      }
    }
    return _waitForResult(grant, paymentId);
  }

  void _checkSameUser(ShellContext ctx, PaymentGrant grant) {
    if (ctx.config?.userId != grant.userId) {
      throw const ShellException(
        ShellErrorCode.unauthenticated,
        'The signed-in user changed',
      );
    }
  }

  Future<PaymentResult> _waitForResult(PaymentGrant grant, String id) async {
    var order = await _loadOrNull(grant, id);
    for (final delay in resultDelays) {
      if (order != null && order.status != PaymentOrderStatus.processing) break;
      await Future<void>.delayed(delay);
      order = await _loadOrNull(grant, id);
    }
    return order == null ? _pending(id) : _result(order);
  }

  Future<PaymentOrder?> _loadOrNull(PaymentGrant grant, String id) async {
    try {
      return await provider.load(grant, id);
    } catch (error) {
      debugPrint('super_app_payments: status failed: $error');
      return null;
    }
  }

  static PaymentResult _closedResult(PaymentOrder order) =>
      switch (order.status) {
        PaymentOrderStatus.expired || PaymentOrderStatus.refunded =>
          throw ShellException(
            ShellErrorCode.failed,
            'order_${order.status.name}',
          ),
        _ => _result(order),
      };

  static PaymentResult _result(PaymentOrder order) => PaymentResult(
    paymentId: order.id,
    status: switch (order.status) {
      PaymentOrderStatus.paid => PaymentResultStatus.paid,
      PaymentOrderStatus.failed ||
      PaymentOrderStatus.expired => PaymentResultStatus.failed,
      PaymentOrderStatus.open ||
      PaymentOrderStatus.processing ||
      PaymentOrderStatus.refunded ||
      PaymentOrderStatus.review => PaymentResultStatus.pending,
    },
  );

  static PaymentResult _pending(String id) =>
      PaymentResult(paymentId: id, status: PaymentResultStatus.pending);
}
