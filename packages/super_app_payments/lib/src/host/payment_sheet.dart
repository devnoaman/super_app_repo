import 'dart:async';
import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';

import '../contract/payment_contract.dart';
import 'payment_colors.dart';
import 'payment_provider.dart';
import 'payment_strings.dart';
import 'super_app_payments.dart';

String _number(PaymentOrder order) => NumberFormat.decimalPatternDigits(
  locale: 'en',
  decimalDigits: order.decimals,
).format(order.amount / pow(10, order.decimals));

String _currency(PaymentOrder order, PaymentStrings strings) =>
    strings.currencySymbol(order.currency) ?? order.currency;

/// `10,000 IQD`, `10.50 USD`.
String formatPaymentAmount(PaymentOrder order, PaymentStrings strings) =>
    '${_number(order)} ${_currency(order, strings)}';

/// One sheet for the whole payment: choose and confirm, wait while the
/// gateway works, then the result. Completes when the sheet is gone.
Future<void> showPaymentSheet(
  BuildContext context, {
  required PaymentDetails details,
  required PaymentStrings strings,
  PaymentColors colors = const PaymentColors(),
}) => showHostSheet<void>(
  context: context,
  builder: (_) =>
      _PaymentSheet(details: details, strings: strings, colors: colors),
);

enum _Step { confirm, processing, paid, pending, failed, error }

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({
    required this.details,
    required this.strings,
    required this.colors,
  });

  final PaymentDetails details;
  final PaymentStrings strings;
  final PaymentColors colors;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late PaymentMethod _method = widget.details.order.methods.first;
  _Step _step = _Step.confirm;
  Timer? _autoClose;

  PaymentOrder get _order => widget.details.order;
  PaymentStrings get _strings => widget.strings;
  PaymentColors get _colors => widget.colors;
  bool get _busy => _step == _Step.processing;

  Future<void> _pay() async {
    setState(() => _step = _Step.processing);
    _Step next;
    try {
      final result = await widget.details.pay(_method);
      next = switch (result.status) {
        PaymentResultStatus.paid => _Step.paid,
        PaymentResultStatus.pending => _Step.pending,
        PaymentResultStatus.failed => _Step.failed,
      };
    } on ShellException {
      next = _Step.error;
    }
    if (!mounted) return;
    setState(() => _step = next);
    // A screen reader user closes it themselves, after hearing it.
    if (next == _Step.paid && !MediaQuery.accessibleNavigationOf(context)) {
      _autoClose = Timer(const Duration(seconds: 2), _close);
    }
  }

  void _close() {
    _autoClose?.cancel();
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _autoClose?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final showsOrder = _step == _Step.confirm || _busy;

    // While money may be moving, neither back, a tap outside nor a drag
    // closes the sheet.
    return PopScope(
      canPop: !_busy,
      child: GestureDetector(
        onVerticalDragUpdate: _busy ? (_) {} : null,
        // The sheet gives its content no height limit, so set one here: with
        // large text the middle scrolls, and the button stays in view.
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: SafeArea(
            top: false,
            child: AnimatedSize(
              duration: duration,
              alignment: Alignment.topCenter,
              curve: Curves.easeOutCubic,
              child: AnimatedSwitcher(
                duration: duration,
                child: showsOrder
                    ? _orderView(context)
                    : _resultView(context, key: ValueKey(_step)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _scrollable(List<Widget> children) => Flexible(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _orderView(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final muted = onSurface.withValues(alpha: 0.6);
    final note = switch (_order.status) {
      PaymentOrderStatus.processing => _strings.resumeNote,
      PaymentOrderStatus.failed => _strings.failedNote,
      _ => null,
    };

    return Padding(
      key: const ValueKey('order'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(muted),
          _scrollable([
            const SizedBox(height: 20),
            _Amount(order: _order, strings: _strings, muted: muted),
            const SizedBox(height: 4),
            Text(
              _strings.payTo(_order.payeeName),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.4, color: muted),
            ),
            const SizedBox(height: 24),
            if (note != null) ...[
              _Note(text: note, accent: _colors.accent),
              const SizedBox(height: 16),
            ],
            Text(
              _strings.method,
              style: TextStyle(fontSize: 13, height: 1.35, color: muted),
            ),
            const SizedBox(height: 8),
            _methods(onSurface, muted),
          ]),
          const SizedBox(height: 20),
          _PrimaryButton(
            colors: _colors,
            label: _busy
                ? _strings.processing
                : _strings.pay(formatPaymentAmount(_order, _strings)),
            busy: _busy,
            onPressed: _busy ? null : _pay,
          ),
        ],
      ),
    );
  }

  Widget _header(Color muted) => Row(
    children: [
      MiniAppMark(miniApp: widget.details.miniApp),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.details.miniApp.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
            if (_order.description.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                _order.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, height: 1.35, color: muted),
              ),
            ],
          ],
        ),
      ),
      IconButton(
        tooltip: _strings.close,
        icon: Icon(Icons.close, color: muted),
        onPressed: _busy ? null : _close,
      ),
    ],
  );

  Widget _methods(Color onSurface, Color muted) => DecoratedBox(
    decoration: BoxDecoration(
      color: onSurface.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        for (final (index, method) in _order.methods.indexed) ...[
          if (index > 0)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 50),
              child: ColoredBox(
                color: onSurface.withValues(alpha: 0.1),
                child: const SizedBox(height: 1, width: double.infinity),
              ),
            ),
          _MethodRow(
            label: method.label,
            selected: method.id == _method.id,
            // One method is a fact, not a choice.
            onTap: _order.methods.length == 1 || _busy
                ? null
                : () => setState(() => _method = method),
            selectable: _order.methods.length > 1,
            muted: muted,
            accent: _colors.accent,
          ),
        ],
      ],
    ),
  );

  Widget _resultView(BuildContext context, {Key? key}) {
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.6);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amount = formatPaymentAmount(_order, _strings);
    final (icon, color, title, message) = switch (_step) {
      _Step.paid => (
        Icons.check_rounded,
        dark ? const Color(0xFF30D158) : const Color(0xFF248A3D),
        _strings.paidTitle,
        '$amount · ${_order.payeeName}',
      ),
      _Step.pending => (
        Icons.schedule_rounded,
        dark ? const Color(0xFFFFB340) : const Color(0xFFB25000),
        _strings.pendingTitle,
        _strings.pendingMessage,
      ),
      _Step.failed => (
        Icons.close_rounded,
        dark ? const Color(0xFFFF6961) : const Color(0xFFD70015),
        _strings.failedTitle,
        _strings.failedMessage,
      ),
      _ => (
        Icons.priority_high_rounded,
        dark ? const Color(0xFFFF6961) : const Color(0xFFD70015),
        _strings.errorTitle,
        _strings.errorMessage,
      ),
    };
    final canRetry = _step == _Step.failed || _step == _Step.error;

    return Padding(
      key: key,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _scrollable([
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.12),
                ),
                child: Icon(icon, size: 34, color: color),
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.4, color: muted),
            ),
          ]),
          const SizedBox(height: 24),
          _PrimaryButton(
            colors: _colors,
            label: canRetry ? _strings.tryAgain : _strings.done,
            // Back to the order, to pick another method before paying.
            onPressed: canRetry
                ? () => setState(() => _step = _Step.confirm)
                : _close,
          ),
          if (canRetry) ...[
            const SizedBox(height: 4),
            HostButton.text(
              tone: HostTone.host(context),
              label: _strings.close,
              onPressed: _close,
            ),
          ],
        ],
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({
    required this.order,
    required this.strings,
    required this.muted,
  });

  final PaymentOrder order;
  final PaymentStrings strings;
  final Color muted;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text.rich(
      TextSpan(
        text: _number(order),
        style: const TextStyle(
          fontSize: 40,
          fontWeight: FontWeight.w700,
          height: 1.15,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        children: [
          TextSpan(
            text: ' ${_currency(order, strings)}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
        ],
      ),
      maxLines: 1,
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.accent});

  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 22, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 14, height: 1.4)),
          ),
        ],
      ),
    ),
  );
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({
    required this.label,
    required this.selected,
    required this.selectable,
    required this.muted,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool selectable;
  final Color muted;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: selectable ? true : null,
    checked: selectable ? selected : null,
    enabled: selectable ? onTap != null : null,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 22,
                color: muted,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 16, height: 1.25),
                ),
              ),
              if (selectable) ...[
                const SizedBox(width: 12),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  size: 22,
                  color: selected ? accent : muted,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.colors,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final PaymentColors colors;
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      backgroundColor: colors.button,
      foregroundColor: colors.onButton,
      disabledBackgroundColor: colors.button.withValues(alpha: 0.7),
      disabledForegroundColor: colors.onButton,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy) ...[
          SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.onButton,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  );
}
