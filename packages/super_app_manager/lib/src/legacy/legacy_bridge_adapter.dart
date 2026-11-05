import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:super_app_common/super_app_common.dart';

import '../capabilities/capability_registry.dart';
import '../capabilities/shell_context.dart';
import '../debug/bridge_debugger.dart';

/// Serves mini apps built with the pre-capability bridge (one JS handler per
/// operation, results pushed back as `onX(...)` calls) on top of
/// [CapabilityRegistry], so the native logic exists once.
///
/// Remove once every deployed mini app uses `EventsHandler.shellInvoke`.
@Deprecated('Legacy bridge for old mini apps; new ones use shellInvoke')
class LegacyBridgeAdapter {
  LegacyBridgeAdapter(this.registry, this.ctx);

  final CapabilityRegistry registry;
  final ShellContext ctx;

  /// Registers the old handler for each declared permission.
  void register(
    InAppWebViewController controller,
    Iterable<String> permissions,
  ) {
    final granted = permissions.toSet();
    for (final route in _routes) {
      if (!granted.contains(route.capability.permission)) continue;
      controller.addDebugJavaScriptHandler(
        handlerName: route.handlerName,
        callback: (args) async {
          final response = await registry.dispatch(
            {
              'op': route.capability.name,
              'payload': route.toPayload(args),
            },
            ctx,
            grantedPermissions: granted,
          );
          final reply = route.toReply(response);
          if (reply == null) return;
          // jsonEncode yields a safely escaped JS string literal.
          final fn = route.replyFunction;
          await controller.sendToMiniApp(
            source: "typeof $fn === 'function' && $fn(${jsonEncode(reply)})",
          );
        },
      );
    }
  }

  static Uint8List? _bytes(Object? ints) => ints is List
      ? Uint8List.fromList(ints.map((e) => e as int).toList())
      : null;

  static Map<String, Object?> _jsonArg(List<dynamic> args) =>
      args.isNotEmpty && args[0] is String
      ? Map<String, Object?>.from(jsonDecode(args[0] as String) as Map)
      : const {};

  /// Old clients only expect a callback on success; failures for
  /// file save / share were reported as `'error: ...'`.
  static String? _okOrError(Map<String, Object?> r) => r['ok'] == true
      ? 'success'
      : 'error: ${r['code']} ${r['message']}'.trim();

  static Object? _dataIfOk(Map<String, Object?> r) =>
      r['ok'] == true ? r['data'] : null;

  static final List<_LegacyRoute> _routes = [
    _LegacyRoute(
      handlerName: EventsHandler.openCmera,
      replyFunction: EventsHandler.onPictureTaken,
      capability: Capabilities.pickImage,
      toPayload: (_) => const PickImageRequest().toJson(),
      toReply: _dataIfOk,
    ),
    _LegacyRoute(
      handlerName: EventsHandler.openScanner,
      replyFunction: EventsHandler.onScanResult,
      capability: Capabilities.scanQr,
      toPayload: (_) => null,
      toReply: _dataIfOk,
    ),
    _LegacyRoute(
      handlerName: EventsHandler.openLocationPicker,
      replyFunction: EventsHandler.onLocationUpdate,
      capability: Capabilities.pickLocation,
      toPayload: (_) => null,
      // Old clients jsonDecode the argument.
      toReply: (r) {
        final data = _dataIfOk(r);
        return data == null ? null : jsonEncode(data);
      },
    ),
    _LegacyRoute(
      handlerName: EventsHandler.onLaunchUriCall,
      replyFunction: EventsHandler.onLaunchUriResult,
      capability: Capabilities.launchUri,
      toPayload: (args) => args.isNotEmpty ? '${args[0]}' : '',
      toReply: (r) {
        final data = _dataIfOk(r);
        return data == null ? null : jsonEncode(data);
      },
    ),
    _LegacyRoute(
      handlerName: EventsHandler.onFileSave,
      replyFunction: EventsHandler.onFileSaveResult,
      capability: Capabilities.saveFile,
      toPayload: (args) {
        final data = _jsonArg(args);
        return SaveFileRequest(
          fileName: data['fileName'] as String? ?? 'file',
          bytes: _bytes(data['data']) ?? Uint8List(0),
        ).toJson();
      },
      toReply: _okOrError,
    ),
    _LegacyRoute(
      handlerName: EventsHandler.onShare,
      replyFunction: EventsHandler.onShareResult,
      capability: Capabilities.share,
      toPayload: (args) {
        final data = _jsonArg(args);
        return ShareRequest(
          text: data['text'] as String? ?? '',
          subject: data['subject'] as String?,
          mimeType: data['mimeType'] as String?,
          fileName: data['fileName'] as String?,
          bytes: _bytes(data['file']),
        ).toJson();
      },
      toReply: _okOrError,
    ),
  ];
}

class _LegacyRoute {
  const _LegacyRoute({
    required this.handlerName,
    required this.replyFunction,
    required this.capability,
    required this.toPayload,
    required this.toReply,
  });

  final String handlerName;
  final String replyFunction;
  final ShellCapability<dynamic, dynamic> capability;
  final Object? Function(List<dynamic> args) toPayload;
  final Object? Function(Map<String, Object?> response) toReply;
}
