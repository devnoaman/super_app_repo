import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';
import 'package:super_app_manager/src/models/mini_app_status.dart';

import '../host_chrome.dart';

class UnAuthorizedMiniAppScreen extends StatefulWidget {
  const UnAuthorizedMiniAppScreen({
    super.key,
    required this.miniApp,
    required this.reason,
    this.onReport,
  });

  final MiniAppEntity miniApp;
  final UnauthorizedReason reason;
  final Future<bool> Function()? onReport;

  @override
  State<UnAuthorizedMiniAppScreen> createState() =>
      _UnAuthorizedMiniAppScreenState();
}

class _UnAuthorizedMiniAppScreenState extends State<UnAuthorizedMiniAppScreen> {
  bool _reporting = false;

  String get _headline => switch (widget.reason) {
    UnauthorizedReason.apiKey => context.samStrings.unauthorizedApiKeyTitle,
    UnauthorizedReason.version => context.samStrings.unauthorizedVersionTitle,
    UnauthorizedReason.insecure => context.samStrings.unauthorizedInsecureTitle,
  };

  String get _message => switch (widget.reason) {
    UnauthorizedReason.apiKey => context.samStrings.unauthorizedApiKeyMessage,
    UnauthorizedReason.version => context.samStrings.unauthorizedVersionMessage,
    UnauthorizedReason.insecure =>
      context.samStrings.unauthorizedInsecureMessage,
  };

  String? get _detail {
    if (widget.reason != UnauthorizedReason.version) return null;
    return context.samStrings.versionNeeds(
      widget.miniApp.version,
      widget.miniApp.requiredVersion,
    );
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
      detail: _detail,
      actions: [
        HostStatusAction.filled(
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
