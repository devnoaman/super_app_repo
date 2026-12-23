import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../utils/bridge_origin_policy.dart';

/// Debug tooling for the Shell <-> Mini App bridge.
///
/// Everything here is a no-op unless [enabled] is true (defaults to debug
/// builds). Lines are printed with a `[miniapp:<name>]` prefix so they show up
/// in both the `flutter run` terminal and the IDE debug console.
class BridgeDebugger {
  BridgeDebugger._();

  static bool enabled = kDebugMode;

  /// Arguments/results longer than this are truncated (base64 images, file bytes).
  static int maxValueLength = 300;

  static final Expando<String> _appNames = Expando('miniAppName');

  /// Since when each mini app has been opening; log lines carry the elapsed
  /// time, so slow launches show where the time went.
  static final _openedAt = <String, Stopwatch>{};

  static void opening(String miniAppName) {
    if (!enabled) return;
    _openedAt[miniAppName] = Stopwatch()..start();
    _log(miniAppName, 'opening');
  }

  static bool _androidDebuggingEnabled = false;

  /// Makes mini-app WebViews debuggable from Chrome (`chrome://inspect`) on
  /// Android. iOS uses [InAppWebViewSettings.isInspectable] instead.
  static Future<void> enableWebContentsDebugging() async {
    if (!enabled || _androidDebuggingEnabled) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _androidDebuggingEnabled = true;
    await InAppWebViewController.setWebContentsDebuggingEnabled(true);
  }

  /// Tags [controller] so the bridge calls it handles carry the mini app name.
  ///
  /// WebView callbacks (console, load events) receive a different controller
  /// instance than `onWebViewCreated`, so their loggers take the name directly.
  static void attach(InAppWebViewController controller, String miniAppName) {
    _appNames[controller] = miniAppName;
    _log(miniAppName, 'WebView created');
  }

  static void logConsole(String miniAppName, ConsoleMessage message) {
    if (!enabled) return;
    final levelName = message.messageLevel.toString();
    final level = switch (levelName) {
      'ERROR' => 1000,
      'WARNING' => 900,
      'DEBUG' => 500,
      _ => 800,
    };
    _log(
      miniAppName,
      '[console.${levelName.toLowerCase()}] ${message.message}',
      level: level,
    );
  }

  static void logLoad(String miniAppName, String event, [Object? detail]) {
    _log(miniAppName, detail == null ? event : '$event: $detail');
  }

  static void logError(String miniAppName, String event, Object? detail) {
    _log(miniAppName, '$event: $detail', level: 1000);
  }

  static void _log(
    String name,
    String message, {
    int level = 800,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!enabled) return;
    final tag = level >= 1000 ? 'ERROR ' : (level >= 900 ? 'WARN ' : '');
    final elapsed = _openedAt[name]?.elapsedMilliseconds;
    final time = elapsed == null ? '' : '+${elapsed}ms ';
    debugPrint('[miniapp:$name] $time$tag$message');
    if (error != null) debugPrint('[miniapp:$name]   $error');
    if (stackTrace != null) debugPrint('$stackTrace');
  }

  static String _short(Object? value) {
    final text = value.toString();
    if (text.length <= maxValueLength) return text;
    return '${text.substring(0, maxValueLength)}… (${text.length} chars)';
  }
}

extension BridgeDebugControllerX on InAppWebViewController {
  /// [addJavaScriptHandler] that rejects calls the controller's
  /// [BridgeOriginPolicy] does not allow, and logs each web -> native call
  /// with its arguments, result and duration.
  void addDebugJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) {
    addJavaScriptHandler(
      handlerName: handlerName,
      callback: (JavaScriptHandlerFunctionData data) async {
        final policy = BridgeOriginPolicy.of(this);
        if (policy != null && !policy.allows(data)) {
          BridgeDebugger._log(
            _miniAppName,
            '✗ $handlerName blocked: ${data.origin} '
            '(${data.isMainFrame ? 'main frame' : 'sub-frame'})',
            level: 1000,
          );
          throw StateError('Bridge access denied for ${data.origin}');
        }
        final args = data.args;
        if (!BridgeDebugger.enabled) return callback(args);
        final watch = Stopwatch()..start();
        BridgeDebugger._log(
          _miniAppName,
          '→ $handlerName(${BridgeDebugger._short(args)})',
        );
        try {
          final result = await callback(args);
          BridgeDebugger._log(
            _miniAppName,
            '← $handlerName ${watch.elapsedMilliseconds}ms'
            '${result == null ? '' : ' = ${BridgeDebugger._short(result)}'}',
          );
          return result;
        } catch (e, st) {
          BridgeDebugger._log(
            _miniAppName,
            '✗ $handlerName failed after ${watch.elapsedMilliseconds}ms',
            level: 1000,
            error: e,
            stackTrace: st,
          );
          rethrow;
        }
      },
    );
  }

  /// [evaluateJavascript] that logs each native -> web event push. It only
  /// reaches a page of the mini app's own origin ([BridgeOriginPolicy.guard]).
  /// [source] must be one expression.
  Future<dynamic> sendToMiniApp({required String source}) async {
    final policy = BridgeOriginPolicy.of(this);
    if (policy == null || policy.origins.isEmpty) {
      BridgeDebugger._log(_miniAppName, '✗ push dropped: no origin policy');
      return null;
    }
    BridgeDebugger._log(_miniAppName, '⇢ ${BridgeDebugger._short(source)}');
    return evaluateJavascript(source: policy.guard(source));
  }

  String get _miniAppName => BridgeDebugger._appNames[this] ?? 'unknown';
}
