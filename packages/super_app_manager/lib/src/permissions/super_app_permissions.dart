import 'package:flutter/foundation.dart' show kIsWeb;
import '../capabilities/shell_context.dart';
import '../ui/super_app_manager_ui.dart';
import 'permission_consent_store.dart';

/// Host-side grants for device capabilities (`camera`, `scan`, …). The
/// catalog allow-list still has to include the permission; this is the
/// user's "Allow" on top of that, remembered per user and mini app.
///
/// ```dart
/// SuperAppPermissions.consent = MyStore();
/// await SuperAppHost.signOut(user.id); // on sign-out
/// ```
abstract final class SuperAppPermissions {
  /// Null user / standalone: no prompt. Inside the host, these permissions
  /// show a sheet the first time. `auth` has its own consent flow.
  static const prompted = {
    'camera',
    'scan',
    'location',
    'fileSave',
    'share',
    'uri',
    'alarm',
    'microphone',
  };

  // sqflite has no web database: the web build (dev only) keeps this in memory.
  static PermissionConsentStore consent = kIsWeb
      ? InMemoryPermissionConsentStore()
      : SqlitePermissionConsentStore();

  static final _inFlight = <String, Future<bool>>{};

  static bool needsPrompt(String permission) => prompted.contains(permission);

  /// `true` when the user has allowed [permission] (or no prompt is needed).
  static Future<bool> ensure(ShellContext ctx, String permission) async {
    if (!needsPrompt(permission)) return true;
    final app = ctx.miniApp;
    if (app == null) return true;

    final userId = ctx.config?.userId ?? '';
    if (await consent.granted(userId, app.id, permission)) return true;

    final key = '$userId\u0000${app.id}\u0000$permission';
    return _inFlight[key] ??= () async {
      try {
        final host = await ctx.openContext();
        final allowed =
            await SuperAppManagerUi.of(
              host,
              listen: false,
            ).promptPermissionConsent(
              host,
              PermissionConsentDetails(miniApp: app, permission: permission),
            );
        if (allowed) await consent.grant(userId, app.id, permission);
        return allowed;
      } finally {
        _inFlight.remove(key);
      }
    }();
  }
}
