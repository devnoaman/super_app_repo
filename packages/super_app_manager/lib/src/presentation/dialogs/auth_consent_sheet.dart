import 'package:flutter/material.dart';

import '../../l10n/super_app_manager_strings.dart';
import '../../mini_app_entity/mini_app_entity.dart';

/// Asks whether [miniApp] may sign the user in with [scopes]. Resolves to
/// `true` when allowed.
Future<bool> showAuthConsentSheet(
  BuildContext context, {
  required MiniAppEntity miniApp,
  required List<String> scopes,
}) async {
  final allowed = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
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
    final logo = miniApp.logoUrl;
    final items = [
      strings.authScopeIdentity,
      for (final s in scopes) strings.authScopeLabel(s),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: miniApp.primaryColor.withValues(alpha: .15),
              foregroundImage: logo == null ? null : NetworkImage(logo),
              child: Icon(Icons.apps_rounded, color: miniApp.primaryColor),
            ),
            const SizedBox(height: 12),
            Text(
              strings.authConsentTitle(miniApp.name),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              strings.authConsentMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            for (final item in items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.check_circle_outline_rounded,
                  color: theme.colorScheme.primary,
                ),
                title: Text(item),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(strings.cancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(strings.allow),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
