import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../auth/super_app_auth.dart';
import '../mini_app_entity/mini_app_entity.dart';
import '../permissions/super_app_permissions.dart';
import '../ui/super_app_manager_ui.dart';
import 'host_chrome.dart';

/// The permissions a mini app declared, with a switch for each one the user
/// can allow again after refusing it.
class MiniAppPermissionAccess extends StatefulWidget {
  const MiniAppPermissionAccess({
    super.key,
    required this.miniApp,
    required this.userId,
    this.onChanged,
    this.tone,
  });

  final MiniAppEntity miniApp;
  final String userId;
  final VoidCallback? onChanged;
  final HostTone? tone;

  @override
  State<MiniAppPermissionAccess> createState() =>
      _MiniAppPermissionAccessState();
}

class _MiniAppPermissionAccessState extends State<MiniAppPermissionAccess> {
  final _granted = <String, bool>{};
  var _ready = false;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _controllable(String permission) =>
      permission == 'auth' || SuperAppPermissions.needsPrompt(permission);

  Future<void> _load() async {
    final next = <String, bool>{};
    for (final permission in widget.miniApp.requiredPermissions) {
      if (!_controllable(permission)) continue;
      next[permission] = await _isGranted(permission);
    }
    if (!mounted) return;
    setState(() {
      _granted
        ..clear()
        ..addAll(next);
      _ready = true;
    });
  }

  Future<bool> _isGranted(String permission) async {
    final app = widget.miniApp;
    if (permission == 'auth') {
      final granted = await SuperAppAuth.consent.granted(
        widget.userId,
        app.id,
      );
      return granted.containsAll({'', ...app.authScopes});
    }
    return SuperAppPermissions.consent.granted(
      widget.userId,
      app.id,
      permission,
    );
  }

  Future<void> _set(String permission, bool allow) async {
    if (_busy || widget.userId.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (allow) {
        final ok = await _ask(permission);
        if (!ok || !mounted) return;
        await _remember(permission);
        await _requestOs(permission);
        if (!mounted) return;
        setState(() => _granted[permission] = true);
      } else {
        await _forget(permission);
        if (!mounted) return;
        setState(() => _granted[permission] = false);
      }
      widget.onChanged?.call();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _ask(String permission) {
    final ui = SuperAppManagerUi.of(context, listen: false);
    final app = widget.miniApp;
    if (permission == 'auth') {
      return ui.promptAuthConsent(
        context,
        AuthConsentDetails(miniApp: app, scopes: app.authScopes),
      );
    }
    return ui.promptPermissionConsent(
      context,
      PermissionConsentDetails(miniApp: app, permission: permission),
    );
  }

  Future<void> _remember(String permission) async {
    final app = widget.miniApp;
    if (permission == 'auth') {
      await SuperAppAuth.consent.grant(
        widget.userId,
        app.id,
        app.authScopes,
      );
      return;
    }
    await SuperAppPermissions.consent.grant(widget.userId, app.id, permission);
  }

  Future<void> _forget(String permission) async {
    final app = widget.miniApp;
    if (permission == 'auth') {
      await SuperAppAuth.consent.revoke(widget.userId, miniAppId: app.id);
      return;
    }
    await SuperAppPermissions.consent.revokeOne(
      widget.userId,
      app.id,
      permission,
    );
  }

  /// Camera and microphone also need the system grant. A permanent refusal
  /// has no system dialog left, so open the app's settings.
  Future<void> _requestOs(String permission) async {
    final os = switch (permission) {
      'camera' => Permission.camera,
      'microphone' => Permission.microphone,
      _ => null,
    };
    if (os == null) return;
    final status = await os.status;
    if (status.isGranted || status.isLimited) return;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return;
    }
    final next = await os.request();
    if (next.isPermanentlyDenied) await openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    return PermissionList(
      permissions: widget.miniApp.requiredPermissions,
      tone: widget.tone,
      trailing: !_ready
          ? null
          : (permission) {
              if (!_controllable(permission)) return null;
              return Switch(
                value: _granted[permission] ?? false,
                onChanged: _busy ? null : (allow) => _set(permission, allow),
              );
            },
    );
  }
}
