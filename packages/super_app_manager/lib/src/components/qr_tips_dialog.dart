import 'package:material_ui/material_ui.dart';

import '../l10n/super_app_manager_strings.dart';
import '../presentation/host_chrome.dart';

Future<void> showQrTipsDialog(BuildContext context) {
  return showHostDialog<void>(
    context: context,
    builder: (context) {
      final strings = context.samStrings;
      final muted = Theme.of(
        context,
      ).colorScheme.onSurface.withValues(alpha: 0.55);
      final tone = HostTone.host(context);

      return HostDialogCard(
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ColoredBox(
              color: ShellColor.hairline,
              child: SizedBox(height: 1),
            ),
            HostButton.ink(
              tone: tone,
              label: strings.gotIt,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.qrHowToUse,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            for (final tip in strings.qrTips)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  tip,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.4, color: muted),
                ),
              ),
          ],
        ),
      );
    },
  );
}
