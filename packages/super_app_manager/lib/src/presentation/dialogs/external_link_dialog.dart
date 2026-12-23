import 'package:material_ui/material_ui.dart';

import '../../l10n/super_app_manager_strings.dart';
import '../../mini_app_entity/mini_app_entity.dart';
import '../host_chrome.dart';

/// Asks before opening a link that leaves [miniApp]. Resolves to `true` when
/// the user chooses to continue in the external browser.
Future<bool> showExternalLinkDialog(
  BuildContext context, {
  required MiniAppEntity miniApp,
  required Uri uri,
}) async {
  final result = await showHostDialog<bool>(
    context: context,
    builder: (_) => _ExternalLinkDialog(miniApp: miniApp, uri: uri),
  );
  return result ?? false;
}

class _ExternalLinkDialog extends StatelessWidget {
  const _ExternalLinkDialog({required this.miniApp, required this.uri});

  final MiniAppEntity miniApp;
  final Uri uri;

  @override
  Widget build(BuildContext context) {
    final strings = context.samStrings;
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.55);
    final isWeb = uri.isScheme('https') || uri.isScheme('http');
    final target = isWeb ? uri.host : uri.toString();

    return HostDialogCard(
      footer: ShellSplitBar(
        dismissLabel: strings.cancel,
        confirmLabel: strings.open,
        onDismiss: () => Navigator.of(context).pop(false),
        onConfirm: () => Navigator.of(context).pop(true),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniAppMark(miniApp: miniApp, size: 40),
          const SizedBox(height: 12),
          Text(
            strings.externalLinkTitle(miniApp.name),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            strings.externalLinkMessage,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.4, color: muted),
          ),
          const SizedBox(height: 10),
          Text(
            target,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, height: 1.35, color: muted),
          ),
        ],
      ),
    );
  }
}
