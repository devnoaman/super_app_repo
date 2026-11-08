import 'dart:convert';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:super_app_common/super_app_common.dart';

import '../../capabilities/capability_registry.dart';
import '../../capabilities/shell_context.dart';
import '../../debug/bridge_debugger.dart';
import '../../legacy/legacy_bridge_adapter.dart';
import '../../mini_app_entity/mini_app_entity.dart';
import '../../models/mini_app_status.dart';
import 'i_mini_app_bridge_repository.dart';

class MiniAppBridgeRepositoryImpl implements IMiniAppBridgeRepository {
  MiniAppBridgeRepositoryImpl({CapabilityRegistry? registry})
    : _registry = registry ?? CapabilityRegistry.instance;

  final CapabilityRegistry _registry;

  @override
  Future<void> initialize({
    required InAppWebViewController controller,
    required Function(MiniAppStatus verificationStatus) onVerified,
    required AppConfig Function() currentConfig,
    required MiniAppEntity miniApp,
  }) async {
    // Without a legacy API key, the mini app is ready on its first bridge
    // call (handlers only answer the mini app's own origin, in the main
    // frame). Catalog entries with an API key wait for `verifyApiKey`.
    // Notify on every handshake so a reload can leave Loading again; the
    // host controller ignores a Verified that is already showing.
    final apiKey = miniApp.apiKey;
    void bridgeCalled() {
      if (apiKey != null && apiKey.isNotEmpty) return;
      onVerified(Verified());
    }

    _addConfigHandler(controller, currentConfig, bridgeCalled);
    _addVerificationHandler(controller, onVerified, apiKey);

    final ctx = ShellContext(miniApp: miniApp, currentConfig: currentConfig);
    final granted = miniApp.requiredPermissions.toSet();
    // A signed-in mini app may queue writes to its own API. The outbox
    // still refuses any other host.
    if (granted.contains('auth')) granted.add('outbox');
    controller.addDebugJavaScriptHandler(
      handlerName: EventsHandler.shellInvoke,
      callback: (args) async {
        bridgeCalled();
        final request = args.isNotEmpty && args[0] is String
            ? jsonDecode(args[0] as String)
            : null;
        final response = await _registry.dispatch(
          request,
          ctx,
          grantedPermissions: granted,
        );
        return jsonEncode(response);
      },
    );

    // ignore: deprecated_member_use_from_same_package
    LegacyBridgeAdapter(_registry, ctx).register(controller, granted);
  }

  /// `verifyApiKey` from mini apps built before the key was deprecated. The
  /// key is only compared when the catalog entry still sets `api_key`.
  void _addVerificationHandler(
    InAppWebViewController controller,
    Function(MiniAppStatus) onVerified,
    String? validApiKey,
  ) {
    controller.addDebugJavaScriptHandler(
      handlerName: EventsHandler.verifyApiKey,
      callback: (args) {
        if (validApiKey == null || validApiKey.isEmpty) {
          onVerified(Verified());
          return;
        }
        final received = args.isNotEmpty ? args[0] : null;
        onVerified(
          received == validApiKey
              ? Verified()
              : const Unauthorized(UnauthorizedReason.apiKey),
        );
      },
    );
  }

  @override
  Future<void> pushConfig({
    required InAppWebViewController controller,
    required AppConfig config,
  }) async {
    // Encoding twice yields a quoted, escaped JS string literal. The typeof
    // guard skips pushes that arrive before the mini app registered its handler;
    // it fetches the latest config itself once ready.
    final payload = jsonEncode(jsonEncode(config.toJson()));
    const fn = EventsHandler.onConfigChanged;
    await controller.sendToMiniApp(
      source: "typeof $fn === 'function' && $fn($payload)",
    );
  }

  void _addConfigHandler(
    InAppWebViewController controller,
    AppConfig Function() currentConfig,
    void Function() bridgeCalled,
  ) {
    controller.addDebugJavaScriptHandler(
      handlerName: EventsHandler.getConfiguration,
      callback: (args) {
        bridgeCalled();
        return jsonEncode(currentConfig().toJson());
      },
    );
  }
}
