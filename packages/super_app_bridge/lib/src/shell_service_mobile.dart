import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';

import 'shell_service_interface.dart';

ShellService getShellService({String? apiKey}) => MobileShellService();

ShellRuntime detectShellRuntime() => ShellRuntime.native;

/// Shell for a mini app running natively on its own (no host).
///
/// Capabilities run in-process through [CapabilityRegistry], using the same
/// handlers and JSON envelopes the host uses for WebView mini apps.
class MobileShellService extends ShellService {
  final _eventController = StreamController<ShellEvent>.broadcast();
  final _readyCompleter = Completer<void>();
  final _config = ValueNotifier<AppConfig?>(null);

  MobileShellService({
    @Deprecated('Ignored: there is no host to check it') String? apiKey,
    CapabilityRegistry? registry,
  }) : _registry = registry ?? CapabilityRegistry.instance {
    debugPrint("ShellService: Initializing (native)");

    // Mobile shell is ready immediately
    _readyCompleter.complete();
    getConfiguration();
  }
  final CapabilityRegistry _registry;

  @override
  ShellRuntime get runtime => ShellRuntime.native;

  @override
  Future<Res> invoke<Req, Res>(
    ShellCapability<Req, Res> capability,
    Req request,
  ) async {
    debugPrint("MobileShellService: invoke ${capability.name}");
    // Round-trip through JSON so standalone runs exercise the same
    // serialization as the WebView bridge.
    final envelope = jsonDecode(
      jsonEncode(ShellEnvelope.request(capability, request)),
    );
    final response = await _registry.dispatch(
      envelope,
      ShellContext(currentConfig: () => _config.value),
    );
    return ShellEnvelope.decodeResponse(
      capability,
      jsonDecode(jsonEncode(response)),
    );
  }

  @override
  ValueListenable<AppConfig?> get config => _config;

  @override
  bool get canDebugUpdateConfig => kDebugMode;

  @override
  void debugUpdateConfig(AppConfig Function(AppConfig current) update) {
    final current = _config.value;
    if (!kDebugMode || current == null) return;
    _config.value = update(current);
  }

  @override
  Stream<ShellEvent> get events => _eventController.stream;

  @override
  void emitEvent(ShellEvent event) => _eventController.add(event);

  @override
  Future<void> get isReady => _readyCompleter.future;

  @override
  void dispose() {
    _eventController.close();
    _config.dispose();
  }

  @override
  // ignore: deprecated_member_use_from_same_package
  Future<void> verify() async {
    // No host to verify against when running standalone.
    debugPrint("MobileShellService: verify called (no-op)");
  }

  @override
  Future<AppConfig?> getConfiguration() async {
    try {
      debugPrint("MobileShellService: requesting configuration...");
      return _config.value = await AppOperations.getConfiguration();
    } catch (e) {
      debugPrint("MobileShellService error: $e");
      return null;
    }
  }
}
