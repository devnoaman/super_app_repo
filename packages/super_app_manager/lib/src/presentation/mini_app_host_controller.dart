import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:super_app_common/models/app_config.dart';

import '../debug/bridge_debugger.dart';
import '../domain/repositories/i_mini_app_bridge_repository.dart';
import '../domain/repositories/mini_app_bridge_repository_impl.dart';
import '../mini_app_entity/mini_app_entity.dart';
import '../models/mini_app_status.dart';

class MiniAppHostState {
  final MiniAppStatus status;
  final bool canGoBack;

  /// Page load, from 0 to 1. The WebView reports this while the mini app
  /// is still on the loading screen.
  final double loadProgress;

  /// The document has finished loading. The page can be shown before the
  /// bridge handshake; that handshake used to leave the bar sitting at 100%.
  final bool pageLoaded;

  const MiniAppHostState({
    required this.status,
    required this.canGoBack,
    this.loadProgress = 0,
    this.pageLoaded = false,
  });

  MiniAppHostState copyWith({
    MiniAppStatus? status,
    bool? canGoBack,
    double? loadProgress,
    bool? pageLoaded,
  }) {
    return MiniAppHostState(
      status: status ?? this.status,
      canGoBack: canGoBack ?? this.canGoBack,
      loadProgress: loadProgress ?? this.loadProgress,
      pageLoaded: pageLoaded ?? this.pageLoaded,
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

  /// How long a loaded page may stay silent before it is shown anyway. A
  /// mini app built without the bridge never calls it, and would otherwise
  /// sit on the loading cover forever.
  static Duration handshakeTimeout = const Duration(seconds: 8);

  void initializeBridge(
    InAppWebViewController controller,
    AppConfig Function() currentConfig,
  ) {
    _bridge.initialize(
      controller: controller,
      currentConfig: currentConfig,
      miniApp: miniApp,
      onVerified: (status) {
        if (_disposed) return;
        if (status is Verified && value.status is Verified) return;
        if (status is Verified) BridgeDebugger.logLoad(miniApp.name, 'shown');
        value = value.copyWith(status: status);
      },
    );
  }

  Future<void> pushConfig(
    InAppWebViewController controller,
    AppConfig config,
  ) => _bridge.pushConfig(controller: controller, config: config);

  void loadFailed(String? errorMessage) {
    if (_disposed) return;
    value = value.copyWith(status: Error(errorMessage));
  }

  void showLoading() {
    if (_disposed) return;
    _handshakeWait?.cancel();
    value = value.copyWith(
      status: Loading(),
      canGoBack: false,
      loadProgress: 0,
      pageLoaded: false,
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
    super.dispose();
  }
}
