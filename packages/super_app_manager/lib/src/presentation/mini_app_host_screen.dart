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
import 'package:super_app_common/events_handler.dart';
import 'package:super_app_common/models/app_config.dart';
import 'package:super_app_manager/src/auth/super_app_auth.dart';
import 'package:super_app_manager/src/debug/bridge_debugger.dart';
import 'package:super_app_manager/src/deep_links/mini_app_deep_link.dart';
import 'package:super_app_manager/src/host/super_app_host.dart';
import 'package:super_app_manager/src/keep_alive/super_app_keep_alive.dart';
import 'package:super_app_manager/src/models/mini_app_status.dart';
import 'package:super_app_manager/src/offline/mini_app_bundle_server.dart';
import 'package:super_app_manager/src/offline/super_app_connectivity.dart';
import 'package:super_app_manager/src/offline/super_app_offline.dart';
import 'package:super_app_manager/src/outbox/super_app_outbox.dart';
import 'package:super_app_manager/src/utils/bridge_origin_policy.dart';
import 'package:super_app_manager/src/utils/extentions.dart';
import 'package:super_app_manager/src/utils/external_link_policy.dart';
import 'package:super_app_manager/src/utils/web_user_events.dart';
import 'package:url_launcher/url_launcher.dart';

import '../mini_app_entity/mini_app_entity.dart';
import 'mini_app_host_controller.dart';
import 'package:watcher/watcher.dart';

import '../typedefs/host_screen_typedefs.dart';
import '../ui/super_app_manager_ui.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';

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
    required this.config,
  });

  @override
  State<MiniAppHostScreen> createState() => _MiniAppHostScreenState();
}

class _MiniAppHostScreenState extends State<MiniAppHostScreen> {
  late final _host = MiniAppHostController(widget.miniApp);
  InAppWebViewController? _webViewController;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  // For debouncing (to prevent multiple reloads on one save)
  Timer? _reloadTimer;

  // File watcher subscription
  StreamSubscription<WatchEvent>? _watcherSubscription;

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

  /// The mini app has been shown, so it is worth keeping alive.
  bool _shown = false;

  /// Mirrors the app bar's scrolled state so it survives keep-alive.
  bool _isScrolled = false;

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
    if (defaultTargetPlatform == TargetPlatform.android) {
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
  }

  StreamSubscription<OutboxChange>? _outboxChanges;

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
      if (_shown && _webViewController != null) {
        KeepAliveRegistry.park(
          ParkedMiniApp(
            miniApp: widget.miniApp,
            userId: widget.config.userId,
            keepAlive: keepAlive,
            bundleServer: _bundleServer,
            isScrolled: _isScrolled,
          ),
        );
      } else {
        KeepAliveRegistry.release(keepAlive);
      }
    }
    SuperAppConnectivity.isOnline.removeListener(_pushConfig);
    _outboxChanges?.cancel();
    _reloadTimer?.cancel();
    _watcherSubscription?.cancel();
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

  void _showInfo(MiniAppEntity miniApp) {
    final details = MiniAppInfoDetails(
      miniApp: miniApp,
      reload: () => _webViewController?.reload(),
    );
    final custom = SuperAppManagerUi.of(context, listen: false).miniAppInfo;
    if (custom != null) {
      custom(context, details);
      return;
    }
    showModalBottomSheet(
      context: context,
      isDismissible: true,
      isScrollControlled: true,
      builder: (context) =>
          _MiniAppInfoSheet(appData: miniApp, onReload: details.reload),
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
          reload: () => _webViewController?.reload(),
          close: () => Navigator.of(context).maybePop(),
        ),
      );
    }
    return _defaultAppBar(context, miniApp);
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

          onPressed: () {
            Navigator.of(context).pop();
          },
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
                    _webViewController?.reload();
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
        return PopScope(
          canPop: !state.canGoBack,
          onPopInvokedWithResult: (bool didPop, result) async {
            // If the pop was prevented (didPop is false), it means the webview can go back,
            // so we command the webview to navigate back.
            if (didPop) {
              return;
            }

            _webViewController?.goBack();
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
                Opacity(
                  // opacity: state.status == Verified() ? 1.0 : 0.0,
                  opacity: 1,
                  child: !_launchResolved
                      ? const SizedBox.shrink()
                      : InAppWebView(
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

                          initialUrlRequest: URLRequest(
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
                            _warm = false;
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
                            // notifier.loadCompleted();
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
                AnimatedOpacity(
                  opacity: 1,
                  // opacity: state.status == Verified() ? 1.0 : 0.0,
                  duration: Durations.medium2,
                  child: _buildStatusOverlay(
                    _displayStatus(state.status),
                    widget.miniApp,
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
    KeepAliveRegistry.evict(widget.miniApp.id, 'web content process gone');
    if (!mounted) return;
    BridgeDebugger.logError(widget.miniApp.name, 'web content gone', 'reload');
    controller.reload();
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
                close: () => Navigator.of(context).maybePop(),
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
            retry: () => _host.retry(_webViewController),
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

// ─── Info bottom sheet ───────────────────────────────────────────────────────
class _MiniAppInfoSheet extends StatelessWidget {
  const _MiniAppInfoSheet({
    required this.appData,
    required this.onReload,
  });
  final MiniAppEntity appData;
  final VoidCallback onReload;

  bool get _isDarkColor => appData.primaryColor.computeLuminance() < 0.4;
  Color get _onColor => _isDarkColor ? Colors.white : Colors.black87;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = theme.scaffoldBackgroundColor;
    final accent = appData.primaryColor;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, controller) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Container(
            color: bg,
            child: CustomScrollView(
              controller: controller,
              slivers: [
                // ── Gradient hero header ────────────────────────────────
                SliverToBoxAdapter(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          accent,
                          Color.lerp(accent, Colors.black, 0.28)!,
                        ],
                      ),
                    ),
                    child: Column(
                      children: [
                        const SizedBox(height: 12),
                        // drag handle
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _onColor.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 28),
                        // logo with glow shadow
                        Container(
                          width: 88,
                          height: 88,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.25),
                                blurRadius: 24,
                                spreadRadius: 2,
                                offset: const Offset(0, 8),
                              ),
                              BoxShadow(
                                color: accent.withOpacity(0.5),
                                blurRadius: 32,
                                spreadRadius: -4,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: (appData.logoUrl == null)
                              ? SizedBox()
                              : ClipOval(
                                  child: Image.network(
                                    appData.logoUrl ?? '',
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Center(
                                      child: Text(
                                        appData.name[0],
                                        style: TextStyle(
                                          fontSize: 36,
                                          fontWeight: FontWeight.bold,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 16),
                        // name
                        Text(
                          appData.name,
                          style: TextStyle(
                            color: _onColor,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // version pill
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _onColor.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _onColor.withOpacity(0.25),
                            ),
                          ),
                          child: Text(
                            'v${appData.version}',
                            style: TextStyle(
                              color: _onColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                      ],
                    ),
                  ),
                ),

                // ── Body content ────────────────────────────────────────
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // stat cards row
                      Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              icon: Icons.verified_rounded,
                              label: context.samStrings.version,
                              value: appData.version,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              icon: Icons.system_update_alt_rounded,
                              label: context.samStrings.minRequiredVersion,
                              value: appData.requiredVersion,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),

                      // about section
                      _SectionLabel(context.samStrings.aboutSection),
                      const SizedBox(height: 10),
                      if (appData.description != null)
                        Text(
                          appData.description ?? '',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.65,
                            color: theme.colorScheme.onSurface.withOpacity(
                              0.78,
                            ),
                          ),
                        ),

                      // permissions section
                      if (appData.requiredPermissions.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        _SectionLabel(context.samStrings.requiredPermissions),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: appData.requiredPermissions
                              .map(
                                (p) => _PermissionChip(
                                  permission: p,
                                  color: accent,
                                ),
                              )
                              .toList(),
                        ),
                      ],

                      const SizedBox(height: 32),

                      // ── Launch CTA ────────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                accent,
                                Color.lerp(accent, Colors.black, 0.22)!,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withOpacity(0.38),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.pop(context),
                              child: Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.rocket_launch_rounded,
                                      color: _isDarkColor
                                          ? Colors.white
                                          : Colors.black87,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      context.samStrings.gotIt,
                                      style: TextStyle(
                                        color: _isDarkColor
                                            ? Colors.white
                                            : Colors.black87,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      8.hGap,
                      //  Reload CTA
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: accent),
                            // gradient: LinearGradient(
                            //   colors: [
                            //     accent,
                            //     // Color.lerp(accent, Colors.black, 0.22)!,
                            //   ],
                            // ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withOpacity(0.38),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                Navigator.pop(context);
                                onReload.call();
                              },
                              child: Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.replay_outlined,
                                      color: _isDarkColor
                                          ? Colors.white
                                          : Colors.black87,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      context.samStrings.reload,
                                      style: TextStyle(
                                        color: _isDarkColor
                                            ? Colors.white
                                            : Colors.black87,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─── Stat card ───────────────────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.55),
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section label ───────────────────────────────────────────────────────────
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
      ),
    );
  }
}

// ─── Permission chip ─────────────────────────────────────────────────────────
class _PermissionChip extends StatelessWidget {
  const _PermissionChip({required this.permission, required this.color});
  final String permission;
  final Color color;

  IconData _icon() {
    final p = permission.toLowerCase();
    if (p.contains('camera')) return Icons.camera_alt_rounded;
    if (p.contains('location')) return Icons.location_on_rounded;
    if (p.contains('mic') || p.contains('audio')) return Icons.mic_rounded;
    if (p.contains('storage') || p.contains('file'))
      return Icons.folder_rounded;
    if (p.contains('draft')) return Icons.edit_note_rounded;
    if (p.contains('contact')) return Icons.contacts_rounded;
    if (p.contains('notif')) return Icons.notifications_rounded;
    if (p.contains('bluetooth')) return Icons.bluetooth_rounded;
    if (p.contains('network') || p.contains('internet')) {
      return Icons.wifi_rounded;
    }
    return Icons.shield_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_icon(), size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            permission,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
