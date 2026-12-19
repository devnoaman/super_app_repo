import 'package:material_ui/material_ui.dart';

import '../../l10n/super_app_manager_strings.dart';
import '../../mini_app_entity/mini_app_entity.dart';
import '../host_chrome.dart';

/// Asks whether [miniApp] may sign the user in with [scopes]. Resolves to
/// `true` when allowed.
Future<bool> showAuthConsentSheet(
  BuildContext context, {
  required MiniAppEntity miniApp,
  required List<String> scopes,
}) async {
  final allowed = await showHostSheet<bool>(
    context: context,
    builder: (_) => _AuthConsentSheet(miniApp: miniApp, scopes: scopes),
  );
  return allowed ?? false;
}

class _AuthConsentSheet extends StatelessWidget {
  const _AuthConsentSheet({required this.miniApp, required this.scopes});

  final MiniAppEntity miniApp;
  final List<String> scopes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = context.samStrings;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final items = [
      strings.authScopeIdentity,
      for (final s in scopes) strings.authScopeLabel(s),
    ];

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HostIdentity(miniApp: miniApp, markSize: 40),
                const SizedBox(height: 18),
                Text(
                  strings.authConsentTitle(miniApp.name),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  strings.authConsentMessage,
                  style: TextStyle(fontSize: 14, height: 1.4, color: muted),
                ),
                const SizedBox(height: 16),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(Icons.person_outline, size: 22, color: muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item,
                            style: const TextStyle(fontSize: 15, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          ShellSplitBar(
            dismissLabel: strings.dontAllow,
            confirmLabel: strings.allow,
            onDismiss: () => Navigator.of(context).pop(false),
            onConfirm: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
  }
}
