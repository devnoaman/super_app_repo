import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:super_app_manager/src/deep_links/mini_app_deep_link.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';
import 'package:super_app_manager/src/presentation/host_chrome.dart';

import 'local_shortcut_pinner.dart';
import 'shortcut_pinner.dart';

export 'shortcut_pinner.dart';

/// Cold-start from a Home Screen shortcut. Set in host `main` before
/// [runApp] so the first frame can skip Super App Home.
abstract final class SuperAppLaunch {
  static String? shortcutMiniAppId;
}

/// Mini apps are pinned by the **host**; they never talk to the launcher.
///
/// ```dart
/// await SuperAppShortcuts.start(); // in main()
/// await SuperAppShortcuts.pin(miniApp);
/// ```
abstract final class SuperAppShortcuts {
  static ShortcutPinner pinner = InMemoryShortcutPinner();

  static bool _started = false;

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    if (pinner is InMemoryShortcutPinner) {
      pinner = LocalShortcutPinner();
    }
    final pending = await pinner.takePendingLaunch();
    if (pending != null && pending.isNotEmpty) {
      SuperAppLaunch.shortcutMiniAppId = pending;
    }
  }

  @visibleForTesting
  static void debugReset() {
    _started = false;
    pinner = InMemoryShortcutPinner();
    SuperAppLaunch.shortcutMiniAppId = null;
  }

  /// Asks the OS to put [app] on the Home Screen. Android shows a pin
  /// dialog; iOS adds a Home Screen quick action (long-press the Super App
  /// icon). Apple has no API for a separate Home Screen icon.
  static Future<ShortcutPinResult> pin(MiniAppEntity app) async {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    return pinner.pin(
      id: app.id,
      name: app.name,
      color: app.primaryColor.toARGB32(),
      uri: MiniAppDeepLink.shortcutUri(app.id).toString(),
      // iOS quick actions only accept SF Symbols, not a downloaded bitmap.
      iconBytes: isIos ? null : await _iconBytes(app.logoUrl),
    );
  }

  /// [pin] plus the host UI: iOS confirms the quick action; Android relies
  /// on the system pin dialog.
  static Future<void> pinFromUi(BuildContext context, MiniAppEntity app) async {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final result = await pin(app);
    if (!context.mounted) return;
    final s = SuperAppManagerStrings.of(context);
    switch (result) {
      case ShortcutPinResult.pinned:
        if (isIos) {
          await showHostDialog<void>(
            context: context,
            builder: (ctx) {
              final tone = HostTone.fromApp(ctx, app);
              final muted = Theme.of(
                ctx,
              ).colorScheme.onSurface.withValues(alpha: 0.55);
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
                      label: s.ok,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MiniAppMark(miniApp: app, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      s.addToHomeScreenPinned,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.addToHomeScreenIosHint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        }
      case ShortcutPinResult.unsupported:
      case ShortcutPinResult.failed:
        await showHostDialog<void>(
          context: context,
          builder: (ctx) {
            final tone = HostTone.fromApp(ctx, app);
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
                    label: s.ok,
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              child: Text(
                s.addToHomeScreenUnsupported,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, height: 1.4),
              ),
            );
          },
        );
      case ShortcutPinResult.canceled:
        break;
    }
  }

  static Future<Uint8List?> _iconBytes(String? logoUrl) async {
    if (logoUrl == null || logoUrl.isEmpty) return null;
    final uri = Uri.tryParse(logoUrl);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return null;
    }
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 3));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        return response.bodyBytes;
      }
    } catch (_) {}
    return null;
  }
}
