import 'package:material_ui/material_ui.dart';

import '../../l10n/super_app_manager_strings.dart';
import '../../mini_app_entity/mini_app_entity.dart';
import '../host_chrome.dart';

/// Asks whether [miniApp] may use [permission]. Resolves to `true` when
/// allowed.
Future<bool> showPermissionConsentSheet(
  BuildContext context, {
  required MiniAppEntity miniApp,
  required String permission,
}) async {
  final allowed = await showHostSheet<bool>(
    context: context,
    builder: (_) => _PermissionConsentSheet(
      miniApp: miniApp,
      permission: permission,
    ),
  );
  return allowed ?? false;
}

class _PermissionConsentSheet extends StatelessWidget {
  const _PermissionConsentSheet({
    required this.miniApp,
    required this.permission,
  });

  final MiniAppEntity miniApp;
  final String permission;

  @override
  Widget build(BuildContext context) {
    final strings = context.samStrings;
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.55);
    final detail = strings.permissionDetail(permission);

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
                  strings.permissionConsentTitle(miniApp.name),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  strings.permissionConsentMessage,
                  style: TextStyle(fontSize: 14, height: 1.4, color: muted),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(permissionIcon(permission), size: 22, color: muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.permissionLabel(permission),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                          if (detail.isNotEmpty)
                            Text(
                              detail,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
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
