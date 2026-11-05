import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';

import '../l10n/super_app_manager_strings.dart';

Future<void> showQrTipsDialog(BuildContext context) {
  final strings = context.samStrings;
  final theme = Theme.of(context);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(Iconsax.scan_barcode, color: theme.colorScheme.primary),
      title: Text(strings.qrHowToUse),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final tip in strings.qrTips)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tip)),
                ],
              ),
            ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.gotIt),
        ),
      ],
    ),
  );
}
