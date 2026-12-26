import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:super_app_common/models/app_config.dart';

import '../debug/bridge_debugger.dart';
import '../domain/repositories/i_mini_app_bridge_repository.dart';
import '../domain/repositories/mini_app_bridge_repository_impl.dart';
import '../mini_app_entity/mini_app_entity.dart';
import '../models/mini_app_status.dart';
import '../utils/web_user_events.dart';

class MiniAppHostState {
  final MiniAppStatus status;
  final bool canGoBack;

  /// Page load, from 0 to 1. The WebView reports this while the mini app
  /// is still on the loading screen.
  final double loadProgress;

  /// The document has finished loading. The page can be shown before the
  /// bridge handshake; that handshake used to leave the bar sitting at 100%.
  final bool pageLoaded;

  /// The mini app has called the bridge, so it can be talked to. It may still
  /// be on the loading screen, drawing its first frame.
  final bool bridgeReady;

  const MiniAppHostState({
    required this.status,
    required this.canGoBack,
    this.loadProgress = 0,
    this.pageLoaded = false,
    this.bridgeReady = false,
  });

  MiniAppHostState copyWith({
    MiniAppStatus? status,
    bool? canGoBack,
    double? loadProgress,
    bool? pageLoaded,
    bool? bridgeReady,
  }) {
    return MiniAppHostState(
      status: status ?? this.status,
      canGoBack: canGoBack ?? this.canGoBack,
      loadProgress: loadProgress ?? this.loadProgress,
      pageLoaded: pageLoaded ?? this.pageLoaded,
      bridgeReady: bridgeReady ?? this.bridgeReady,
    );
  }
}

/// Load status and back navigation of one `MiniAppHostScreen`.
class MiniAppHostController extends ValueNotifier<MiniAppHostState> {
  MiniAppHostController(
    this.miniApp, {
    IMiniAppBridgeRepository? bridgeRepository,
  }) : _bridge = bridgeRepository ?? MiniAppBridgeRepositoryImpl(),
       super(MiniAppHostState(status: Loading(), canGoBack: false));

  final MiniAppEntity miniApp;
  final IMiniAppBridgeRepository _bridge;
  bool _disposed = false;
  Timer? _handshakeWait;
  Timer? _frameWait;

  /// Counts loads, so an answer about the page before a reload is dropped.
  int _load = 0;

  /// How long a loaded page may stay silent before it is shown anyway. A
  /// mini app built without the bridge never calls it, and would otherwise
  /// sit on the loading cover forever.
  static Duration handshakeTimeout = const Duration(seconds: 8);

  /// How long a mini app that has called the bridge may take to paint before
  /// it is shown anyway: its first frame may have failed.
  static Duration firstFrameTimeout = const Duration(seconds: 10);

  /// With [waitForFirstFrame], a Flutter web mini app stays under the loading
  /// screen until it has painted. It calls the bridge as it starts, before it
  /// draws anything, and used to be shown empty until then. Leave it off for
  /// a page that is not on screen: browsers do not paint those.
  void initializeBridge(
    InAppWebViewController controller,
    AppConfig Function() currentConfig, {
    bool waitForFirstFrame = true,
  }) {
    _bridge.initialize(
      controller: controller,
      currentConfig: currentConfig,
      miniApp: miniApp,
      onVerified: (status) => bridgeAnswered(
        status,
        awaitsFirstFrame: waitForFirstFrame
            ? () async {
                final answer = await controller.evaluateJavascript(
                  source: WebUserEvents.awaitsFirstFrame,
                );
                return '$answer'.contains('drawing');
              }
            : null,
      ),
    );
  }

  /// The mini app called the bridge ([Verified]) or was refused.
  /// [awaitsFirstFrame] asks the page whether it has yet to paint; null shows
  /// it at once.
  @visibleForTesting
  void bridgeAnswered(
    MiniAppStatus status, {
    Future<bool> Function()? awaitsFirstFrame,
  }) {
    if (_disposed) return;
    if (status is! Verified) {
      // Refused: a frame painted later must not uncover it.
      _frameWait?.cancel();
      _load++;
      value = value.copyWith(status: status, bridgeReady: false);
      return;
    }
    // Every later bridge call lands here too.
    if (value.status is Verified || value.bridgeReady) return;
    _handshakeWait?.cancel();
    value = value.copyWith(bridgeReady: true);
    if (awaitsFirstFrame == null) {
      _show();
      return;
    }
    BridgeDebugger.logLoad(
      miniApp.name,
      'started; waiting for its first frame',
    );
    _frameWait = Timer(firstFrameTimeout, () {
      BridgeDebugger.logLoad(
        miniApp.name,
        'no first frame after ${firstFrameTimeout.inSeconds}s; showing the page',
      );
      _show();
    });
    unawaited(_showUnlessDrawing(awaitsFirstFrame, _load));
  }

  Future<void> _showUnlessDrawing(
    Future<bool> Function() awaitsFirstFrame,
    int load,
  ) async {
    bool drawing;
    try {
      drawing = await awaitsFirstFrame();
    } catch (_) {
      drawing = false;
    }
    if (!drawing && load == _load) _show();
  }

  /// The page has painted. Before its first bridge call this changes nothing:
  /// the page is asked again then.
  void firstFrameDrawn() {
    if (value.bridgeReady) _show();
  }

  void _show() {
    _frameWait?.cancel();
    if (_disposed || value.status is Verified) return;
    BridgeDebugger.logLoad(miniApp.name, 'shown');
    value = value.copyWith(status: Verified());
  }

  Future<void> pushConfig(
    InAppWebViewController controller,
    AppConfig config,
  ) => _bridge.pushConfig(controller: controller, config: config);

  void loadFailed(String? errorMessage) {
    if (_disposed) return;
    _frameWait?.cancel();
    _load++;
    value = value.copyWith(status: Error(errorMessage), bridgeReady: false);
  }

  void showLoading() {
    if (_disposed) return;
    _handshakeWait?.cancel();
    _frameWait?.cancel();
    _load++;
    value = value.copyWith(
      status: Loading(),
      canGoBack: false,
      loadProgress: 0,
      pageLoaded: false,
      bridgeReady: false,
    );
  }

  /// Moves the loading bar forward. A finished document is not a painted
  /// mini app: [pageLoaded] only marks that the file is in, and the loading
  /// cover stays up until the bridge handshake.
  void reportLoadProgress(int percent) {
    if (_disposed) return;
    final next = percent.clamp(0, 100) / 100;
    final loaded = value.pageLoaded || percent >= 100;
    if (next <= value.loadProgress && loaded == value.pageLoaded) return;
    final justLoaded = loaded && !value.pageLoaded;
    value = value.copyWith(
      loadProgress: next > value.loadProgress ? next : null,
      pageLoaded: loaded,
    );
    // Progress can reach 100 before onLoadStop, which then finds the page
    // already loaded; start the wait here too.
    if (justLoaded) _waitForHandshake();
  }

  /// The document finished. The mini app engine may still be starting.
  void markPageLoaded() {
    if (_disposed || value.pageLoaded) return;
    value = value.copyWith(pageLoaded: true);
    _waitForHandshake();
  }

  void _waitForHandshake() {
    _handshakeWait?.cancel();
    if (value.bridgeReady) return;
    final apiKey = miniApp.apiKey;
    if (apiKey != null && apiKey.isNotEmpty) return;
    _handshakeWait = Timer(handshakeTimeout, () {
      if (_disposed || value.status is! Loading) return;
      BridgeDebugger.logLoad(
        miniApp.name,
        'no bridge call after ${handshakeTimeout.inSeconds}s; showing the page',
      );
      debugPrint(
        '[super_app_manager] ${miniApp.name} loaded but never called the shell '
        'bridge. Showing it anyway; build it with super_app_bridge so it gets '
        'its configuration, sign-in and capabilities.',
      );
      value = value.copyWith(status: Verified());
    });
  }

  void refuse(UnauthorizedReason reason) {
    if (_disposed) return;
    value = value.copyWith(status: Unauthorized(reason), canGoBack: false);
  }

  Future<void> retry(InAppWebViewController? controller) async {
    showLoading();
    await controller?.reload();
  }

  void updateCanGoBack(bool canGoBack) {
    if (_disposed || value.canGoBack == canGoBack) return;
    value = value.copyWith(canGoBack: canGoBack);
  }

  @override
  void dispose() {
    _disposed = true;
    _handshakeWait?.cancel();
    _frameWait?.cancel();
    super.dispose();
  }
}
