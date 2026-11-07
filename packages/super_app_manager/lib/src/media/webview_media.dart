import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:super_app_common/super_app_common.dart';

import '../capabilities/shell_context.dart';
import '../mini_app_entity/mini_app_entity.dart';
import '../permissions/super_app_permissions.dart';
import '../utils/bridge_origin_policy.dart';

/// Grants WebView `getUserMedia` (WebRTC) only when the catalog lists the
/// matching permission, the user has consented, and the OS has granted it.
abstract final class WebViewMedia {
  /// Override in tests. Returns whether the OS allowed [permission]
  /// (`camera` or `microphone`).
  @visibleForTesting
  static Future<bool> Function(String permission)? requestOs;

  static Set<String> catalogPermissionsFor(PermissionResourceType resource) {
    if (resource == PermissionResourceType.MICROPHONE) {
      return const {'microphone'};
    }
    if (resource == PermissionResourceType.CAMERA) {
      return const {'camera'};
    }
    if (resource == PermissionResourceType.CAMERA_AND_MICROPHONE) {
      return const {'camera', 'microphone'};
    }
    return const {};
  }

  static Future<PermissionResponse> decide({
    required PermissionRequest request,
    required MiniAppEntity miniApp,
    required AppConfig? config,
    required Set<String> allowedOrigins,
  }) async {
    final origin = BridgeOriginPolicy.originOf(request.origin);
    if (!allowedOrigins.contains(origin)) {
      return PermissionResponse(action: PermissionResponseAction.DENY);
    }
    if (request.frame != null && !request.frame!.isMainFrame) {
      return PermissionResponse(action: PermissionResponseAction.DENY);
    }

    final declared = miniApp.requiredPermissions.toSet();
    final ctx = ShellContext(miniApp: miniApp, currentConfig: () => config);
    final granted = <PermissionResourceType>[];

    for (final resource in request.resources) {
      final needed = catalogPermissionsFor(resource);
      if (needed.isEmpty) continue;
      if (!needed.every(declared.contains)) continue;
      var ok = true;
      for (final permission in needed) {
        try {
          if (!await SuperAppPermissions.ensure(ctx, permission)) {
            ok = false;
            break;
          }
        } on ShellException {
          ok = false;
          break;
        }
        if (!await _os(permission)) {
          ok = false;
          break;
        }
      }
      if (ok) granted.add(resource);
    }

    if (granted.isEmpty) {
      return PermissionResponse(action: PermissionResponseAction.DENY);
    }
    return PermissionResponse(
      resources: granted,
      action: PermissionResponseAction.GRANT,
    );
  }

  static Future<bool> _os(String permission) async {
    final override = requestOs;
    if (override != null) return override(permission);
    final os = switch (permission) {
      'camera' => Permission.camera,
      'microphone' => Permission.microphone,
      _ => null,
    };
    if (os == null) return true;
    final status = await os.request();
    return status.isGranted || status.isLimited;
  }
}
