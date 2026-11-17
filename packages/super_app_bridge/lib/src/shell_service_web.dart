import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:super_app_bridge/src/shell_service_interface.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:web/web.dart' as html;

ShellService getShellService({String? apiKey}) =>
    WebShellService(apiKey: apiKey);

// The InAppWebView bridge object is checked too, for hosts that predate the
// marker; both are defined before page scripts run.
ShellRuntime detectShellRuntime() =>
    globalContext.has(EventsHandler.hostMarker) ||
        globalContext.has(EventsHandler.handlerName)
    ? ShellRuntime.superApp
    : ShellRuntime.browser;

@JS('window.flutter_inappwebview.callHandler')
external JSPromise<JSAny?> _callHandler(JSString handlerName, JSAny? args1);

/// Shell for a web mini app loaded inside the Super App's WebView.
///
/// Every capability is one `callHandler('shellInvoke', envelope)` whose
/// Promise resolves with the response envelope.
class WebShellService extends ShellService {
  WebShellService({this.apiKey})
    : runtime = detectShellRuntime(),
      launchRoute = _readMarker('launchRoute'),
      hostId = _readMarker('host') {
    debugPrint("ShellService: Initializing ($runtime)");
    _reassembleOnHotReload();
    if (!isInSuperApp) {
      _readyCompleter.complete();
      return;
    }
    _initialize();
    getConfiguration();
  }

  @Deprecated('See getShellService')
  final String? apiKey;

  @override
  final ShellRuntime runtime;

  @override
  final String? launchRoute;

  @override
  final String? hostId;

  static Timer? _hotReloadWatch;

  /// With `flutter run -d web-server`, hot reload swaps the code in but its
  /// rebuild request (`ext.flutter.reassemble`) never reaches the page, so
  /// the page rebuilds itself when the DDC runtime counts a reload.
  static void _reassembleOnHotReload() {
    if (!kDebugMode || kIsWasm || _hotReloadWatch != null) return;
    final embedder = globalContext['dartDevEmbedder'];
    if (embedder == null || !embedder.isA<JSObject>()) return;
    int generation() {
      final value = (embedder as JSObject)['hotReloadGeneration'];
      return value != null && value.isA<JSNumber>()
          ? (value as JSNumber).toDartInt
          : 0;
    }

    var seen = generation();
    _hotReloadWatch = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final current = generation();
      if (current == seen) return;
      seen = current;
      WidgetsBinding.instance.reassembleApplication();
    });
  }

  static String? _readMarker(String key) {
    final marker = globalContext[EventsHandler.hostMarker];
    if (marker == null || !marker.isA<JSObject>()) return null;
    final value = (marker as JSObject)[key];
    if (value == null) return null;
    if (value.isA<JSString>()) return (value as JSString).toDart;
    final dartified = value.dartify();
    return dartified is String && dartified.isNotEmpty ? dartified : null;
  }

  static const _noHost = ShellException(
    ShellErrorCode.notSupported,
    'Not running inside a Super App',
  );

  final _eventController = StreamController<ShellEvent>.broadcast();
  final _readyCompleter = Completer<void>();
  final _config = ValueNotifier<AppConfig?>(null);

  @override
  ValueListenable<AppConfig?> get config => _config;

  @override
  bool get canDebugUpdateConfig => false;

  @override
  void debugUpdateConfig(AppConfig Function(AppConfig current) update) {}

  @override
  Stream<ShellEvent> get events => _eventController.stream;

  @override
  void emitEvent(ShellEvent event) => _eventController.add(event);

  @override
  Future<void> get isReady => _readyCompleter.future;

  /// Checks if the JS bridge is ready, or waits for the ready event.
  void _initialize() {
    if (html.window.hasProperty(EventsHandler.handlerName.toJS).toDart) {
      debugPrint("ShellService: Bridge found immediately.");
      _registerJsHandlers();
      _readyCompleter.complete();
    } else {
      debugPrint(
        "ShellService: Bridge not found, awaiting platform ready event...",
      );
      html.window.addEventListener(
        EventsHandler.platformReady,
        ((html.Event event) {
          debugPrint("ShellService: Platform ready event received.");
          _registerJsHandlers();
          _readyCompleter.complete();
        }).toJS,
      );
    }
  }

  /// Registers the JS functions the host calls to push updates.
  void _registerJsHandlers() {
    globalContext.setProperty(
      EventsHandler.onConfigChanged.toJS,
      ((JSString json) {
        try {
          _config.value = AppConfig.fromJson(jsonDecode(json.toDart));
        } catch (e) {
          emitEvent(ShellErrorEvent("Failed to parse config update", e));
        }
      }).toJS,
    );
    globalContext.setProperty(
      EventsHandler.onOutboxChanged.toJS,
      ((JSString json) {
        try {
          emitEvent(
            OutboxChangedEvent(OutboxItem.fromJson(jsonDecode(json.toDart))),
          );
        } catch (e) {
          emitEvent(ShellErrorEvent("Failed to parse outbox update", e));
        }
      }).toJS,
    );
    globalContext.setProperty(
      EventsHandler.onNavigate.toJS,
      ((JSString route) {
        final path = route.toDart;
        // The app still gets the event, so it can fall back to its home.
        final handled = routeGuard?.call(path) ?? true;
        emitEvent(NavigateEvent(path));
        return handled.toJS;
      }).toJS,
    );
    globalContext.setProperty(
      EventsHandler.onBack.toJS,
      (() => ShellService.popInApp().toJS).toJS,
    );
    globalContext.setProperty(
      EventsHandler.onSessionChanged.toJS,
      ((JSString? userId) {
        emitEvent(SessionChangedEvent(userId?.toDart));
      }).toJS,
    );
    globalContext.setProperty(
      EventsHandler.onVisibilityChanged.toJS,
      ((JSBoolean visible) {
        emitEvent(VisibilityChangedEvent(visible.toDart));
      }).toJS,
    );
    globalContext.setProperty(
      EventsHandler.onCallAction.toJS,
      ((JSString json) {
        try {
          emitEvent(CallActionEvent.fromJson(jsonDecode(json.toDart)));
        } catch (e) {
          emitEvent(ShellErrorEvent("Failed to parse call action", e));
        }
      }).toJS,
    );
    globalContext.setProperty(
      EventsHandler.onHostMessage.toJS,
      ((JSString json) {
        try {
          emitEvent(HostMessageEvent.fromJson(jsonDecode(json.toDart)));
        } catch (e) {
          emitEvent(ShellErrorEvent("Failed to parse host message", e));
        }
      }).toJS,
    );
    debugPrint("ShellService: JS handlers registered.");
  }

  double? _reportedOffset;

  @override
  void reportScrollOffset(double pixels) {
    final offset = pixels.clamp(0, double.infinity).roundToDouble();
    if (offset == _reportedOffset) return;
    final setOffset = EventsHandler.setScrollOffset.toJS;
    // Older hosts don't inject it.
    if (!globalContext.hasProperty(setOffset).toDart) return;
    _reportedOffset = offset;
    globalContext.callMethod(setOffset, offset.toJS);
  }

  @override
  void dispose() {
    _eventController.close();
    _config.dispose();
  }

  @override
  Future<Res> invoke<Req, Res>(
    ShellCapability<Req, Res> capability,
    Req request,
  ) async {
    if (!isInSuperApp) throw _noHost;
    await isReady;
    final JSAny? raw;
    try {
      raw = await _callHandler(
        EventsHandler.shellInvoke.toJS,
        jsonEncode(ShellEnvelope.request(capability, request)).toJS,
      ).toDart;
    } catch (e) {
      throw ShellException(ShellErrorCode.failed, 'Bridge call failed: $e');
    }
    if (raw == null) {
      // Hosts built before capabilities have no shellInvoke handler.
      throw const ShellException(
        ShellErrorCode.notSupported,
        'This Super App version does not support shellInvoke',
      );
    }
    final response = raw.isA<JSString>()
        ? jsonDecode((raw as JSString).toDart)
        : raw.dartify();
    return ShellEnvelope.decodeResponse(capability, response);
  }

  @override
  // ignore: deprecated_member_use_from_same_package
  Future<void> verify() async {
    if (!isInSuperApp) return;
    await isReady;
    try {
      // ignore: deprecated_member_use_from_same_package
      final key = apiKey ?? '';
      await _callHandler(EventsHandler.verifyApiKey.toJS, key.toJS).toDart;
    } catch (e) {
      debugPrint("Error: Could not send API key. $e");
      emitEvent(ShellErrorEvent("API key verification failed", e));
    }
  }

  @override
  Future<AppConfig?> getConfiguration() async {
    if (!isInSuperApp) return null;
    await isReady;
    try {
      debugPrint("ShellService: Requesting configuration...");
      final result = await _callHandler(
        EventsHandler.getConfiguration.toJS,
        null,
      ).toDart;
      if (result == null) {
        debugPrint("ShellService: getConfiguration received null result.");
        return null;
      }
      final json = jsonDecode((result as JSString).toDart);
      return _config.value = AppConfig.fromJson(json);
    } catch (e) {
      debugPrint("Error: Could not get configuration from shell: $e");
      emitEvent(ShellErrorEvent("Get configuration failed", e));
      return null;
    }
  }
}
