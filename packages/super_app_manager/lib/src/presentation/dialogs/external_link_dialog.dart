import 'package:flutter/material.dart';

import '../../l10n/super_app_manager_strings.dart';
import '../../mini_app_entity/mini_app_entity.dart';

/// Asks before opening a link that leaves [miniApp]. Resolves to `true` when
/// the user chooses to continue in the external browser.
Future<bool> showExternalLinkDialog(
  BuildContext context, {
  required MiniAppEntity miniApp,
  required Uri uri,
}) async {
  final result = await showDialog<bool>(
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
    final theme = Theme.of(context);
    final strings = context.samStrings;
    final target = uri.host.isNotEmpty ? uri.host : uri.toString();

    return AlertDialog(
      icon: Icon(
        Icons.open_in_new_rounded,
        color: miniApp.primaryColor == Colors.white
            ? theme.colorScheme.primary
            : miniApp.primaryColor,
      ),
      title: Text(strings.externalLinkTitle(miniApp.name)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(strings.externalLinkMessage),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              target,
              textDirection: TextDirection.ltr,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(strings.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(strings.proceed),
        ),
      ],
    );
  }
}
