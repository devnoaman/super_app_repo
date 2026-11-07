import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/super_app_manager_strings.dart';
import '../ui/super_app_manager_ui.dart';

/// Default "Send report": the user shares the diagnostic text. Hosts that
/// post to a backend set [SuperAppManagerUi.sendReport] instead.
Future<bool> shareMiniAppReport(
  BuildContext context,
  MiniAppReportDetails details,
) async {
  final strings = SuperAppManagerStrings.of(context);
  final lines = [
    details.miniApp.name,
    details.kind.name,
    if (details.message != null && details.message!.isNotEmpty)
      details.message!,
    if (details.reason != null) details.reason!.name,
    details.miniApp.version,
    details.miniApp.url,
  ];
  await SharePlus.instance.share(
    ShareParams(text: lines.join('\n'), subject: strings.sendReport),
  );
  return true;
}
