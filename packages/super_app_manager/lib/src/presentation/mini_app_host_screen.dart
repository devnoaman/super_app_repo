// ignore_for_file: deprecated_member_use_from_same_package
// The screen now takes the MiniApp as a parameter.
import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
// import 'package:shared/shared.dart';
import 'package:flutter_popup/flutter_popup.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/auth/super_app_auth.dart';
import 'package:super_app_manager/src/debug/bridge_debugger.dart';
import 'package:super_app_manager/src/deep_links/mini_app_deep_link.dart';
import 'package:super_app_manager/src/host/super_app_host.dart';
import 'package:super_app_manager/src/keep_alive/super_app_keep_alive.dart';
import 'package:super_app_manager/src/media/super_app_call_session.dart';
import 'package:super_app_manager/src/media/super_app_calls.dart';
import 'package:super_app_manager/src/media/webview_media.dart';
import 'package:super_app_manager/src/models/mini_app_status.dart';
import 'package:super_app_manager/src/offline/mini_app_bundle_server.dart';
import 'package:super_app_manager/src/offline/super_app_connectivity.dart';
import 'package:super_app_manager/src/offline/super_app_offline.dart';
import 'package:super_app_manager/src/outbox/super_app_outbox.dart';
import 'package:super_app_manager/src/utils/bridge_origin_policy.dart';
import 'package:super_app_manager/src/utils/external_link_policy.dart';
import 'package:super_app_manager/src/utils/web_user_events.dart';
import 'package:url_launcher/url_launcher.dart';

import '../mini_app_entity/mini_app_entity.dart';
import 'mini_app_host_controller.dart';
import '../typedefs/host_screen_typedefs.dart';
import '../utils/app_version.dart';
import '../ui/super_app_manager_ui.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'host_chrome.dart';
import 'mini_app_info_sheet.dart';

class MiniAppHostScreen extends StatefulWidget {
  final MiniAppEntity miniApp;

  @Deprecated(
    'Use SuperAppManagerUiScope(ui: SuperAppManagerUi(loading: ...)). '
    'Will be removed in the next major version.',
  )
  final LoadingScreenBuilder? loadingScreenBuilder;

  @Deprecated(
    'Use SuperAppManagerUiScope(ui: SuperAppManagerUi(error: ...)), which also '
    'covers WebView load failures. Will be removed in the next major version.',
  )
  final ErrorScreenBuilder? errorScreenBuilder;

  @Deprecated(
    'Use SuperAppManagerUiScope(ui: SuperAppManagerUi(unauthorized: ...)). '
    'Will be removed in the next major version.',
  )
  final UnauthorizedScreenBuilder? unauthorizedScreenBuilder;

  @Deprecated(
    'Use SuperAppManagerUiScope(ui: SuperAppManagerUi(appBar: ...)). '
    'Will be removed in the next major version.',
  )
  final AppBarBuilder? appBarBuilder;
  final HostScreenType hostScreenType;
  final bool extendBodyBehindAppBar;
  final AppConfig config;

  /// Raw touch / wheel deltas inside the mini-app page, batched per frame.
  /// Not needed for the app bar's scrolled state, which is tracked anyway.
  final OnPageScrolledCallback? onPageScrolled;

  /// Route to open the mini app at, e.g. `/settings` from a deep link. The
  /// mini app reads it as `ShellService.launchRoute`. Anything that is not an
  /// in-app path (see [MiniAppDeepLink.normalizeRoute]) is ignored.
  final String? initialRoute;

  /// When set (Home Screen shortcut launch), close / system back calls this
  /// instead of popping the Super App navigator. Hosts typically replace
  /// the stack with Super App Home — iOS ignores [SystemNavigator.pop].
  final VoidCallback? onExit;

  final bool top;
  final bool start;
  final bool end;
  final bool bottom;

  static final Map<String, _MiniAppHostScreenState> _open = {};

  /// Whether a host screen for [miniAppId] is currently mounted.
  static bool isOpen(String miniAppId) => _open.containsKey(miniAppId);

  /// The open host screen's context for [miniAppId], for UI that capability
  /// handlers show on the calling mini app's behalf.
  static BuildContext? contextOf(String miniAppId) =>
      _open[miniAppId]?._scaffoldKey.currentContext;

  /// Asks the open [miniAppId] to show [route] (`NavigateEvent` in the mini
  /// app). False when it is not open, the route is not an in-app path, or
  /// the mini app does not handle navigation (older bridge); reopen it with
  /// [initialRoute] then.
  static Future<bool> navigate(String miniAppId, String route) async {
    final state = _open[miniAppId];
    final safe = MiniAppDeepLink.normalizeRoute(route);
    if (state == null || safe == null) return false;
    return state._navigate(safe);
  }

  const MiniAppHostScreen({
    super.key,
    required this.miniApp,
    required this.hostScreenType,
    @Deprecated('Use SuperAppManagerUi.loading') this.loadingScreenBuilder,
    @Deprecated('Use SuperAppManagerUi.error') this.errorScreenBuilder,
    @Deprecated('Use SuperAppManagerUi.unauthorized')
    this.unauthorizedScreenBuilder,
    @Deprecated('Use SuperAppManagerUi.appBar') this.appBarBuilder,
    this.extendBodyBehindAppBar = false,
    this.onPageScrolled,
    this.initialRoute,
    this.onExit,
    this.top = true,
    this.start = true,
    this.end = true,
    this.bottom = true,
    required this.config,
  });

  @override
  State<MiniAppHostScreen> createState() => _MiniAppHostScreenState();
}

class _MiniAppHostScreenState extends State<MiniAppHostScreen> {
  late final _host = MiniAppHostController(widget.miniApp);
  InAppWebViewController? _webViewController;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  late var _linkPolicy = ExternalLinkPolicy(Uri.parse(widget.miniApp.url));

  // Serves the installed offline bundle; null when loading from the URL.
  MiniAppBundleServer? _bundleServer;
  bool _launchResolved = false;
  late BridgeOriginPolicy _bridgePolicy;

  UserScript? _bundleFetchScript;

  /// Lets the WebView outlive this screen (see [SuperAppKeepAlive]); null
  /// when keep-alive is off.
  InAppWebViewKeepAlive? _keepAlive;

  /// Reattached to a kept-alive WebView: the page is already running, so it
  /// won't make the first bridge call that normally reveals it.
  bool _warm = false;

  /// Close must leave the mini app even when the WebView still has history.
  bool _closing = false;

  /// The mini app has been shown, so it is worth keeping alive.
  bool _shown = false;

  /// Mirrors the app bar's scrolled state so it survives keep-alive.
  bool _isScrolled = false;

  /// Bumped on an explicit reload so the WebView is created fresh. `loadUrl`
  /// on the existing view never re-runs the mini app's bridge handshake, so
  /// the host splash would stay up forever.
  int _webViewEpoch = 0;

  Future<void> _resolveLaunch() async {
    final server = await SuperAppOffline.prepare(widget.miniApp);
    if (server != null && server.origin.scheme == MiniAppBundleServer.scheme) {
      _bundleFetchScript = UserScript(
        source: await server.customSchemeFetchScript(),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      );
    }
    if (!mounted) return;
    if (server != null) {
      BridgeDebugger.logLoad(
        widget.miniApp.name,
        'offline bundle ${server.bundle.version}',
        server.origin,
      );
    }
    setState(() => _applyLaunch(server));
  }

  void _applyLaunch(MiniAppBundleServer? server) {
    _bundleServer = server;
    _bridgePolicy = BridgeOriginPolicy([
      Uri.parse(widget.miniApp.url),
      ?server?.origin,
    ]);
    _launchResolved = true;
    if (server != null) {
      _linkPolicy = ExternalLinkPolicy(
        Uri.parse(widget.miniApp.url),
        localOrigin: server.origin,
      );
    }
  }

  void _setVisible(bool visible) {
    final controller = _webViewController;
    if (controller == null) return;
    const fn = EventsHandler.onVisibilityChanged;
    controller
        .sendToMiniApp(source: "typeof $fn === 'function' && $fn($visible)")
        .catchError((_) {});
    if (defaultTargetPlatform == TargetPlatform.android &&
        (visible || !SuperAppCallSession.isActive(widget.miniApp.id))) {
      (visible ? controller.resume() : controller.pause()).catchError((_) {});
    }
  }

  /// A kept-alive page is reattached: catch it up on what changed while it
  /// was closed.
  Future<void> _resumeWarm(InAppWebViewController controller) async {
    _initialLoadDone = true;
    _pushConfig();
    _setVisible(true);
    _host.updateCanGoBack(await controller.canGoBack());
    final route = MiniAppDeepLink.normalizeRoute(widget.initialRoute);
    if (route != null && !await _navigate(route)) {
      BridgeDebugger.logError(widget.miniApp.name, 'route not handled', route);
    }
    _deliverPendingCall();
  }

  /// Mini apps served by `flutter run` on this machine change on every
  /// restart, so they bypass the HTTP cache. Everything else (including the
  /// main.dart.js and CanvasKit downloads) follows the server's cache headers.
  bool get _isLocalDevServer {
    final host = Uri.tryParse(widget.miniApp.url)?.host ?? '';
    return host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2';
  }

  // Redirects while the mini app first loads (auth, CDN) are not user links.
  bool _initialLoadDone = false;

  // iOS reports window.open through both onCreateWindow and
  // shouldOverrideUrlLoading; only prompt once.
  bool _externalPromptOpen = false;

  /// The host's config plus what the shell itself knows (connectivity).
  AppConfig get _config => widget.config.copyWith(
    isOnline: SuperAppConnectivity.isOnline.value,
  );

  void _pushConfig() {
    final controller = _webViewController;
    if (controller == null) return;
    _host.pushConfig(controller, _config);
  }

  // iOS never completes a scheme request answered with null, so misses get
  // an empty body (the API has no status code).
  Future<CustomSchemeResponse?> _serveCustomScheme(WebUri url) async {
    final server = _bundleServer;
    if (server == null || !server.handles(url)) return null;
    final res = await server.respond(url);
    if (res.statusCode != 200) {
      BridgeDebugger.logError(widget.miniApp.name, 'bundle 404', url);
    }
    return CustomSchemeResponse(
      data: res.data,
      contentType: res.contentType,
      contentEncoding: res.isText ? 'utf-8' : '',
    );
  }

  Future<WebResourceResponse?> _serveIntercepted(WebUri url) async {
    final server = _bundleServer;
    if (server == null || !server.handles(url)) return null;
    final res = await server.respond(url);
    if (res.statusCode != 200) {
      BridgeDebugger.logError(widget.miniApp.name, 'bundle 404', url);
    }
    return WebResourceResponse(
      data: res.data,
      contentType: res.contentType,
      contentEncoding: res.isText ? 'utf-8' : null,
      statusCode: res.statusCode,
      reasonPhrase: res.statusCode == 200 ? 'OK' : 'Not Found',
      headers: const {'Cache-Control': 'no-cache'},
    );
  }

  void _pushCallAction(CallActionEvent event) {
    const fn = EventsHandler.onCallAction;
    final payload = jsonEncode(jsonEncode(event.toJson()));
    _webViewController?.sendToMiniApp(
      source: "typeof $fn === 'function' && $fn($payload)",
    );
  }

  void _deliverPendingCall() {
    final pending = SuperAppCalls.pendingFor(widget.miniApp.id);
    if (pending == null) return;
    _pushCallAction(CallActionEvent(CallAction.answered, pending));
  }

  Future<bool> _navigate(String route) async {
    final controller = _webViewController;
    if (controller == null) return false;
    const fn = EventsHandler.onNavigate;
    try {
      final handled = await controller.sendToMiniApp(
        source:
            "typeof $fn === 'function' && $fn(${jsonEncode(route)}) === true",
      );
      return handled == true;
    } catch (e) {
      BridgeDebugger.logError(widget.miniApp.name, 'navigate failed', e);
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    MiniAppHostScreen._open[widget.miniApp.id] = this;
    BridgeDebugger.opening(widget.miniApp.name);
    BridgeDebugger.enableWebContentsDebugging();
    SuperAppConnectivity.isOnline.addListener(_pushConfig);
    if (!widget.miniApp.meetsRequiredVersion) {
      KeepAliveRegistry.evict(widget.miniApp.id, 'required version');
      _host.refuse(UnauthorizedReason.version);
      SuperAppOutbox.start();
      return;
    }
    // A page from `flutter run -d web-server` stays connected to the debug
    // service while parked, and hot reload only reaches the first connected
    // page, so dev servers always start fresh.
    final keepAlive = SuperAppKeepAlive.enabled && !_isLocalDevServer;
    final parked = keepAlive
        ? KeepAliveRegistry.take(widget.miniApp, widget.config.userId)
        : null;
    if (parked != null) {
      _warm = true;
      _keepAlive = parked.keepAlive;
      _isScrolled = parked.isScrolled;
      _applyLaunch(parked.bundleServer);
    } else {
      if (keepAlive) _keepAlive = InAppWebViewKeepAlive();
      _resolveLaunch();
    }
    SuperAppOutbox.start();
    _outboxChanges = SuperAppOutbox.changes
        .where(
          (c) =>
              c.miniAppId == widget.miniApp.id &&
              c.userId == widget.config.userId,
        )
        .listen((change) {
          final payload = jsonEncode(jsonEncode(change.item.toJson()));
          const fn = EventsHandler.onOutboxChanged;
          _webViewController?.sendToMiniApp(
            source: "typeof $fn === 'function' && $fn($payload)",
          );
        });
    _callActions = SuperAppCalls.actions
        .where((e) => e.call.miniAppId == widget.miniApp.id)
        .listen(_pushCallAction);
  }

  StreamSubscription<OutboxChange>? _outboxChanges;
  StreamSubscription<CallActionEvent>? _callActions;

  @override
  void didUpdateWidget(covariant MiniAppHostScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) _pushConfig();
    final oldUser = oldWidget.config.userId;
    final newUser = widget.config.userId;
    if (oldUser != newUser) {
      SuperAppAuth.clearTokens(userId: oldUser);
      SuperAppKeepAlive.clear();
      const fn = EventsHandler.onSessionChanged;
      final arg = jsonEncode(newUser.isEmpty ? null : newUser);
      _webViewController?.sendToMiniApp(
        source: "typeof $fn === 'function' && $fn($arg)",
      );
    }
  }

  // The WebView widget is disposed before this state, so the page is told
  // here, while it can still be reached.
  @override
  void deactivate() {
    if (_keepAlive != null && _shown) _setVisible(false);
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    if (_keepAlive != null && _shown) _setVisible(true);
  }

  @override
  void dispose() {
    if (MiniAppHostScreen._open[widget.miniApp.id] == this) {
      MiniAppHostScreen._open.remove(widget.miniApp.id);
    }
    final keepAlive = _keepAlive;
    if (keepAlive != null) {
      if (_webViewController != null) {
        KeepAliveRegistry.park(
          ParkedMiniApp(
            miniApp: widget.miniApp,
            userId: widget.config.userId,
            keepAlive: keepAlive,
            bundleServer: _bundleServer,
            isScrolled: _isScrolled,
          ),
        );
        if (_bundleServer == null) {
          unawaited(SuperAppOffline.capture(widget.miniApp));
        }
      } else {
        KeepAliveRegistry.release(keepAlive);
      }
    }
    SuperAppConnectivity.isOnline.removeListener(_pushConfig);
    _outboxChanges?.cancel();
    _callActions?.cancel();
    _host.dispose();
    super.dispose();
  }

  Future<void> _confirmAndOpenExternally(Uri uri) async {
    if (!mounted || _externalPromptOpen) return;
    BridgeDebugger.logLoad(widget.miniApp.name, 'external link', uri);
    _externalPromptOpen = true;
    final bool proceed;
    try {
      proceed = await SuperAppManagerUi.of(
        context,
        listen: false,
      ).confirmExternalLink(context, widget.miniApp, uri);
    } finally {
      _externalPromptOpen = false;
    }
    if (!proceed) return;
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            context.samStrings.couldNotOpenLink(
              '${uri.host.isEmpty ? uri : uri.host}',
            ),
          ),
        ),
      );
    }
  }

  /// Reloads from the launch URL. `WebView.reload()` / `loadUrl` on the
  /// existing view leave Flutter-web mini apps without a bridge handshake,
  /// so the host splash never dismisses. A new WebView follows the same
  /// path as the first open.
  void _reloadMiniApp() {
    if (!mounted) return;
    _warm = false;
    _initialLoadDone = false;
    _shown = false;
    _isScrolled = false;
    _webViewController = null;
    final stale = _keepAlive;
    _keepAlive = SuperAppKeepAlive.enabled && !_isLocalDevServer
        ? InAppWebViewKeepAlive()
        : null;
    if (stale != null) unawaited(KeepAliveRegistry.release(stale));
    _host.showLoading();
    setState(() => _webViewEpoch++);
  }

  void _showInfo(MiniAppEntity miniApp) {
    final details = MiniAppInfoDetails(
      miniApp: miniApp,
      reload: _reloadMiniApp,
    );
    final custom = SuperAppManagerUi.of(context, listen: false).miniAppInfo;
    if (custom != null) {
      custom(context, details);
      return;
    }
    showHostSheet(
      context: context,
      builder: (context) => MiniAppInfoSheet(
        miniApp: miniApp,
        onReload: details.reload,
      ),
    );
  }

  PreferredSizeWidget? _buildAppBar(
    BuildContext context,
    MiniAppEntity miniApp,
    bool isScrolled,
  ) {
    final legacy = widget.appBarBuilder;
    if (legacy != null) {
      return legacy(miniApp, context, isScrolled, () => _showInfo(miniApp));
    }
    final custom = SuperAppManagerUi.of(context).appBar;
    if (custom != null) {
      return custom(
        context,
        MiniAppBarDetails(
          miniApp: miniApp,
          isScrolled: isScrolled,
          showInfo: () => _showInfo(miniApp),
          reload: _reloadMiniApp,
          close: _exit,
        ),
      );
    }
    return _defaultAppBar(context, miniApp);
  }

  void _exit() {
    if (!mounted) return;
    if (widget.onExit != null) {
      widget.onExit!();
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    // PopScope blocks the route while the WebView can go back (system
    // back should walk history). The close control still has to leave.
    if (_closing) return;
    _closing = true;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  PreferredSizeWidget _defaultAppBar(
    BuildContext context,
    MiniAppEntity miniApp,
  ) {
    final size = MediaQuery.sizeOf(context);
    return AppBar(
      title: Text(miniApp.name),
      backgroundColor: miniApp.primaryColor,
      leadingWidth: 100,
      leading: Center(
        child: TextButton.icon(
          style: ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(
              miniApp.primaryColor == Colors.white
                  ? Colors.red.withAlpha(20)
                  : Colors.white,
            ),
            foregroundColor: WidgetStatePropertyAll(
              Colors.red,
            ),
          ),

          onPressed: _exit,
          label: Text(context.samStrings.close),
          icon: Icon(Icons.close),
        ),
      ),
      actions: [
        CustomPopup(
          // backgroundColor: Colors.red,
          barrierColor: miniApp.primaryColor.withAlpha(75),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: size.width * .4,
              // maxHeight: size.width*.4,
              minWidth: size.width * .4,
              maxWidth: size.width * .4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  onTap: () {
                    Navigator.of(context).pop();
                    _reloadMiniApp();
                  },
                  leading: Icon(Icons.refresh),
                  title: Text(context.samStrings.reload),
                ),
                ListTile(
                  onTap: () {
                    Navigator.of(context).pop();
                    _showInfo(miniApp);
                  },
                  leading: Icon(
                    Icons.perm_device_info_rounded,
                  ),
                  title: Text(context.samStrings.aboutApp),
                ),
              ],
            ),
          ),

          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
            ),
            child: Icon(Icons.info_outline),
          ),
        ),
      ],
    );
  }

  void _setScrolled(bool value) {
    if (value == _isScrolled || !mounted) return;
    setState(() => _isScrolled = value);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MiniAppHostState>(
      valueListenable: _host,
      builder: (context, state, _) {
        final overlayStatus = _displayStatus(state.status);
        return PopScope(
          canPop: widget.onExit == null && (_closing || !state.canGoBack),
          onPopInvokedWithResult: (bool didPop, result) async {
            if (didPop) return;
            if (!_closing && state.canGoBack) {
              _webViewController?.goBack();
              return;
            }
            if (widget.onExit != null) _exit();
          },
          child: Scaffold(
            key: _scaffoldKey,
            extendBodyBehindAppBar: widget.extendBodyBehindAppBar,
            appBar: widget.hostScreenType == HostScreenType.fullScreen
                ? null
                : _buildAppBar(context, widget.miniApp, _isScrolled),
            body: Stack(
              children: [
                // state.status == MiniAppStatus.verified
                // ?
                _webViewSafeArea(
                  Opacity(
                  // opacity: state.status == Verified() ? 1.0 : 0.0,
                  opacity: 1,
                  child: !_launchResolved
                      ? const SizedBox.shrink()
                      : InAppWebView(
                          key: ValueKey(_webViewEpoch),
                          keepAlive: _keepAlive,
                          // onScrollChanged: (controller, x, y) {
                          //   print('onScrollChanged: $x, $y');
                          // },
                          initialSettings: InAppWebViewSettings(
                            javaScriptEnabled: true,
                            isInspectable: BridgeDebugger.enabled,
                            textZoom: 100,
                            useShouldOverrideUrlLoading: true,
                            // Route target=_blank / window.open to onCreateWindow.
                            supportMultipleWindows: true,
                            javaScriptCanOpenWindowsAutomatically: true,
                            allowsInlineMediaPlayback: true,
                            mediaPlaybackRequiresUserGesture: false,
                            cacheMode: _isLocalDevServer
                                ? CacheMode.LOAD_NO_CACHE
                                : CacheMode.LOAD_DEFAULT,
                            resourceCustomSchemes:
                                _bundleServer?.origin.scheme ==
                                    MiniAppBundleServer.scheme
                                ? const [MiniAppBundleServer.scheme]
                                : const [],
                            useShouldInterceptRequest:
                                _bundleServer?.origin.scheme == 'https',
                            javaScriptHandlersForMainFrameOnly: true,
                            javaScriptHandlersOriginAllowList:
                                _bridgePolicy.patterns,
                          ),
                          onLoadResourceWithCustomScheme:
                              (controller, request) =>
                                  _serveCustomScheme(request.url),
                          shouldInterceptRequest: (controller, request) =>
                              _serveIntercepted(request.url),
                          // 1. INJECT THE JAVASCRIPT FIX
                          initialUserScripts: UnmodifiableListView([
                            ?_bundleFetchScript,
                            if (kDebugMode) WebUserEvents.permissionsStandIn,
                            WebUserEvents.hostMarker(
                              hostId: SuperAppHost.id,
                              launchRoute: MiniAppDeepLink.normalizeRoute(
                                widget.initialRoute,
                              ),
                            ),
                            ...WebUserEvents.all,
                            WebUserEvents.scrollTracking(
                              sendDeltas: widget.onPageScrolled != null,
                            ),
                          ]),

                          initialUrlRequest: _warm
                              ? null
                              : URLRequest(
                                  url: WebUri(
                                    _bundleServer
                                            ?.startUrl(widget.miniApp.url)
                                            .toString() ??
                                        widget.miniApp.url,
                                  ),
                                ),
                          onConsoleMessage: (_, message) =>
                              BridgeDebugger.logConsole(
                                widget.miniApp.name,
                                message,
                              ),
                          onPermissionRequest: (controller, request) =>
                              WebViewMedia.decide(
                                request: request,
                                miniApp: widget.miniApp,
                                config: _config,
                                allowedOrigins: _bridgePolicy.origins,
                              ),
                          onWebViewCreated: (controller) {
                            BridgeDebugger.attach(
                              controller,
                              widget.miniApp.name,
                            );
                            _webViewController = controller;
                            _bridgePolicy.attach(controller);

                            controller.addJavaScriptHandler(
                              handlerName: EventsHandler.onScrollState,
                              callback: (List<dynamic> args) =>
                                  _setScrolled(args.firstOrNull == true),
                            );
                            if (widget.onPageScrolled != null) {
                              controller.addJavaScriptHandler(
                                handlerName: EventsHandler.onScroll,
                                callback: (List<dynamic> args) {
                                  if (args.isEmpty) return;
                                  final data = args[0] as Map<dynamic, dynamic>;
                                  widget.onPageScrolled!(
                                    (data['deltaX'] as num?)?.toDouble() ?? 0,
                                    (data['deltaY'] as num?)?.toDouble() ?? 0,
                                  );
                                },
                              );
                            }

                            _host.initializeBridge(
                              controller,
                              () => _config,
                            );
                            if (_warm) _resumeWarm(controller);
                          },
                          onRenderProcessGone: (controller, detail) =>
                              _onWebContentGone(controller),
                          onWebContentProcessDidTerminate: (controller) =>
                              _onWebContentGone(controller),
                          shouldOverrideUrlLoading: (controller, action) async {
                            final uri = action.request.url;
                            if (uri == null ||
                                !action.isForMainFrame ||
                                !_initialLoadDone ||
                                !_linkPolicy.isExternal(uri)) {
                              return NavigationActionPolicy.ALLOW;
                            }
                            unawaited(_confirmAndOpenExternally(uri));
                            return NavigationActionPolicy.CANCEL;
                          },
                          onCreateWindow: (controller, action) async {
                            final uri = action.request.url;
                            if (uri == null || uri.toString().isEmpty) {
                              return false;
                            }
                            if (_linkPolicy.isExternal(uri)) {
                              unawaited(_confirmAndOpenExternally(uri));
                            } else {
                              await controller.loadUrl(
                                urlRequest: URLRequest(url: uri),
                              );
                            }
                            return false;
                          },
                          onUpdateVisitedHistory:
                              (controller, url, isReload) async {
                                final canGoBack = await controller.canGoBack();
                                _host.updateCanGoBack(canGoBack);
                                // canWebViewGoBack = canGoBack;
                              },
                          onLoadStart: (controller, url) {
                            if (_warm) return;
                            _setScrolled(false);
                            BridgeDebugger.logLoad(
                              widget.miniApp.name,
                              'load start',
                              url,
                            );
                          },
                          onLoadStop: (controller, url) {
                            _initialLoadDone = true;
                            BridgeDebugger.logLoad(
                              widget.miniApp.name,
                              'load stop',
                              url,
                            );
                            _deliverPendingCall();
                          },
                          onReceivedError: (controller, request, error) {
                            BridgeDebugger.logError(
                              widget.miniApp.name,
                              'load error ${error.type}',
                              '${request.url} ${error.description}',
                            );
                            _host.loadFailed(error.description);
                          },
                          onReceivedHttpError: (controller, request, response) {
                            BridgeDebugger.logError(
                              widget.miniApp.name,
                              'HTTP ${response.statusCode}',
                              request.url,
                            );
                          },
                        ),
                ),
                ),
                if (overlayStatus is! Verified)
                  Positioned.fill(
                    child: _buildStatusOverlay(
                      overlayStatus,
                      widget.miniApp,
                    ),
                  ),
                if (widget.onExit != null &&
                    widget.hostScreenType == HostScreenType.fullScreen)
                  SafeArea(
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: IconButton(
                        tooltip: context.samStrings.close,
                        onPressed: _exit,
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _webViewSafeArea(Widget child) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SafeArea(
      top: widget.top,
      bottom: widget.bottom,
      left: rtl ? widget.end : widget.start,
      right: rtl ? widget.start : widget.end,
      child: child,
    );
  }

  MiniAppStatus _displayStatus(MiniAppStatus status) {
    final shown =
        status is Verified ||
        (_warm && (status is Loading || status is Verifying));
    if (!shown) return status;
    if (!_shown) {
      _shown = true;
      if (_warm) BridgeDebugger.logLoad(widget.miniApp.name, 'shown (warm)');
    }
    return status is Verified ? status : Verified();
  }

  /// The page's process was killed (memory, crash). A visible mini app
  /// reloads; a kept-alive one is dropped.
  void _onWebContentGone(InAppWebViewController controller) {
    if (!mounted) return;
    KeepAliveRegistry.evict(widget.miniApp.id, 'web content process gone');
    BridgeDebugger.logError(widget.miniApp.name, 'web content gone', 'reload');
    _reloadMiniApp();
  }

  Widget _buildStatusOverlay(MiniAppStatus status, MiniAppEntity miniApp) {
    final ui = SuperAppManagerUi.of(context);
    switch (status) {
      case Unauthorized():
        return widget.unauthorizedScreenBuilder?.call(miniApp) ??
            ui.buildUnauthorized(
              context,
              MiniAppUnauthorizedDetails(
                miniApp: miniApp,
                reason: status.reason,
                close: _exit,
              ),
            );
      case Loading():
        return widget.loadingScreenBuilder?.call() ??
            ui.buildLoading(context, miniApp);
      case Verifying():
        return ui.buildVerifying(context, miniApp);
      case Error():
        final legacy = widget.errorScreenBuilder;
        if (legacy != null) {
          return legacy(status.message ?? '', StackTrace.current);
        }
        return ui.buildError(
          context,
          MiniAppErrorDetails(
            miniApp: miniApp,
            message: status.message,
            retry: _reloadMiniApp,
          ),
        );
      case Verified():
        return Container();
    }
  }
}

class AboutAppDialog extends StatelessWidget {
  const AboutAppDialog({super.key, required this.miniApp});
  final MiniAppEntity miniApp;
  @override
  Widget build(BuildContext context) {
    var size = MediaQuery.sizeOf(context);

    return Center(
      child: Card(
        child: SizedBox(
          width: size.width * .6,
          height: size.width * .6,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadiusGeometry.circular(12),

                  child: Image.network(
                    miniApp.logoUrl ?? '',
                    width: size.width * .2,
                  ),
                ),
                Text(miniApp.name),
                Text(miniApp.description ?? ''),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
