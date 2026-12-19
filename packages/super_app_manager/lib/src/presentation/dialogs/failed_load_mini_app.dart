import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';

import '../host_chrome.dart';

enum MiniAppFailureReason {
  network,
  timeout,
  serverError,
  notFound,
  unknown,
}

class FailedToLoadMiniAppScreen extends StatefulWidget {
  const FailedToLoadMiniAppScreen({
    super.key,
    required this.miniApp,
    required this.reason,
    this.onRetry,
    this.errorCode,
    this.onReport,
  });

  final MiniAppEntity miniApp;
  final MiniAppFailureReason reason;
  final VoidCallback? onRetry;
  final Future<bool> Function()? onReport;
  final String? errorCode;

  @override
  State<FailedToLoadMiniAppScreen> createState() =>
      _FailedToLoadMiniAppScreenState();
}

class _FailedToLoadMiniAppScreenState extends State<FailedToLoadMiniAppScreen> {
  bool _retrying = false;
  bool _reporting = false;

  String get _headline => switch (widget.reason) {
    MiniAppFailureReason.network => context.samStrings.failedNetworkTitle,
    MiniAppFailureReason.timeout => context.samStrings.failedTimeoutTitle,
    MiniAppFailureReason.serverError => context.samStrings.failedServerTitle,
    MiniAppFailureReason.notFound => context.samStrings.failedNotFoundTitle,
    MiniAppFailureReason.unknown => context.samStrings.failedUnknownTitle,
  };

  String get _message => switch (widget.reason) {
    MiniAppFailureReason.network => context.samStrings.failedNetworkMessage,
    MiniAppFailureReason.timeout => context.samStrings.failedTimeoutMessage,
    MiniAppFailureReason.serverError => context.samStrings.failedServerMessage,
    MiniAppFailureReason.notFound => context.samStrings.failedNotFoundMessage,
    MiniAppFailureReason.unknown => context.samStrings.failedUnknownMessage,
  };

  Future<void> _retry() async {
    if (_retrying || widget.onRetry == null) return;
    setState(() => _retrying = true);
    widget.onRetry!();
    if (mounted) setState(() => _retrying = false);
  }

  Future<void> _report() async {
    if (_reporting || widget.onReport == null) return;
    setState(() => _reporting = true);
    var sent = false;
    try {
      sent = await widget.onReport!();
    } catch (_) {
      sent = false;
    }
    if (!mounted) return;
    setState(() => _reporting = false);
    final strings = context.samStrings;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(sent ? strings.reportSentTitle : strings.reportFailed),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.samStrings;
    return HostStatusPage(
      miniApp: widget.miniApp,
      title: _headline,
      message: _message,
      detail: widget.errorCode,
      actions: [
        if (widget.onRetry != null)
          HostStatusAction.filled(
            label: _retrying ? strings.retrying : strings.retry,
            onPressed: _retry,
            loading: _retrying,
          ),
        HostStatusAction.outlined(
          label: strings.back,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        if (widget.onReport != null)
          HostStatusAction.text(
            label: strings.sendReport,
            onPressed: _report,
            loading: _reporting,
          ),
      ],
    );
  }
}
