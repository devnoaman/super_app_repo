import 'package:flutter/foundation.dart';
import 'package:super_app_common/super_app_common.dart';

import '../permissions/super_app_permissions.dart';
import 'capability_handler.dart';
import 'handlers/default_handlers.dart';
import 'shell_context.dart';

/// Maps capability names to their [CapabilityHandler]s and runs requests
/// arriving as [ShellEnvelope]s.
///
/// The host app can add its own capabilities:
/// `CapabilityRegistry.instance.register(MyHandler());`
class CapabilityRegistry {
  CapabilityRegistry([
    Iterable<CapabilityHandler<dynamic, dynamic>> handlers = const [],
  ]) {
    handlers.forEach(register);
  }

  /// A registry with every built-in handler.
  factory CapabilityRegistry.withDefaults() =>
      CapabilityRegistry(defaultCapabilityHandlers());

  /// Shared registry used by the host WebView and standalone mini apps.
  static CapabilityRegistry instance = CapabilityRegistry.withDefaults();

  final Map<String, CapabilityHandler<dynamic, dynamic>> _handlers = {};

  /// Registers (or replaces) the handler for its capability.
  void register(CapabilityHandler<dynamic, dynamic> handler) {
    _handlers[handler.capability.name] = handler;
  }

  bool supports(String name) => _handlers.containsKey(name);

  /// Runs a request envelope (`{op, payload}`) and returns a response
  /// envelope. Never throws.
  ///
  /// [grantedPermissions] are the calling mini app's declared permissions;
  /// null grants everything (standalone mini app).
  Future<Map<String, Object?>> dispatch(
    Object? envelope,
    ShellContext ctx, {
    Set<String>? grantedPermissions,
  }) async {
    if (envelope is! Map) {
      return ShellEnvelope.failure(
        ShellErrorCode.failed,
        'Malformed request: $envelope',
      );
    }
    final op = envelope['op'];
    final handler = _handlers[op];
    if (handler == null) {
      return ShellEnvelope.failure(
        ShellErrorCode.unknownCapability,
        'No handler for "$op"',
      );
    }
    final permission = handler.capability.permission;
    if (permission != Capabilities.noPermission &&
        grantedPermissions != null &&
        !grantedPermissions.contains(permission)) {
      return ShellEnvelope.failure(
        ShellErrorCode.permissionDenied,
        '"$op" requires the "$permission" permission',
      );
    }
    if (grantedPermissions != null &&
        SuperAppPermissions.needsPrompt(permission) &&
        !await SuperAppPermissions.ensure(ctx, permission)) {
      return ShellEnvelope.failure(
        ShellErrorCode.permissionDenied,
        'User denied the "$permission" permission',
      );
    }
    try {
      return ShellEnvelope.success(
        await handler.handleJson(ctx, envelope['payload']),
      );
    } on ShellException catch (e) {
      return ShellEnvelope.failure(e.code, e.message);
    } catch (e, st) {
      debugPrint('CapabilityRegistry: "$op" failed: $e\n$st');
      return ShellEnvelope.failure(ShellErrorCode.failed, '"$op" failed');
    }
  }
}
