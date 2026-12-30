// ignore_for_file: deprecated_member_use_from_same_package
// The screen now takes the MiniApp as a parameter.
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_popup/flutter_popup.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/auth/super_app_auth.dart';
import 'package:super_app_manager/src/debug/bridge_debugger.dart';
import 'package:super_app_manager/src/deep_links/mini_app_deep_link.dart';
import 'package:super_app_manager/src/host/super_app_host.dart';
import 'package:super_app_manager/src/keep_alive/super_app_keep_alive.dart';
import 'package:super_app_manager/src/media/super_app_call_session.dart';
import 'package:super_app_manager/src/media/super_app_calls.dart';
import 'package:super_app_manager/src/messages/super_app_messages.dart';
import 'package:super_app_manager/src/media/webview_media.dart';
import 'package:super_app_manager/src/models/mini_app_status.dart';
import 'package:super_app_manager/src/offline/kept_copy_watch.dart';
import 'package:super_app_manager/src/offline/mini_app_bundle_server.dart';
import 'package:super_app_manager/src/offline/super_app_connectivity.dart';
import 'package:super_app_manager/src/offline/super_app_offline.dart';
import 'package:super_app_manager/src/outbox/super_app_outbox.dart';
import 'package:super_app_manager/src/utils/bridge_origin_policy.dart';
import 'package:super_app_manager/src/utils/secure_url.dart';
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

Uint8List? _packFace;

const _packFaceName = 'NotoSansArabic-Regular.ttf';

/// The face Flutter web would otherwise download from fonts.gstatic.com.
/// Loaded once so the WebView thread is not waiting on an asset read.
Future<void> _warmPackFace() async {
  if (_packFace != null) return;
  try {
    final data = await rootBundle.load(
      'packages/shared/fonts/$_packFaceName',
    );
    _packFace = data.buffer.asUint8List();
  } catch (error) {
    debugPrint('offline font: $error');
  }
}

/// Copies the face into the installed pack so the page can load it from
/// its own origin. A fetch to fonts.gstatic.com is cross-origin and fails
/// while the phone is offline.
Future<void> _installPackFace(Directory bundle) async {
  await _warmPackFace();
  final face = _packFace;
  if (face == null) return;
  final file = File('${bundle.path}/fonts/$_packFaceName');
  if (file.existsSync() && file.lengthSync() == face.length) return;
  await file.parent.create(recursive: true);
  await file.writeAsBytes(face, flush: true);
  debugPrint('offline font ready ${file.path}');
}

const _fontFetchScript =
    '''
(function () {
  var nativeFetch = window.fetch;
  if (!nativeFetch) return;
  var local = new URL('fonts/$_packFaceName', location.href).href;
  window.fetch = function (input, init) {
    var url = typeof input === 'string' ? input : (input && input.url) || '';
    if (url.indexOf('fonts.gstatic.com') !== -1 || url.indexOf('fonts.googleapis.com') !== -1) {
      return nativeFetch.call(this, local, init);
    }
    return nativeFetch.call(this, input, init);
  };
})();
''';

bool _isCdnFont(Uri url) {
  final host = url.host;
  return host == 'fonts.gstatic.com' || host == 'fonts.googleapis.com';
}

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

  /// Loads out of view, then parks the page so the real open is instant.
  /// A background host is not "open": sheets and navigation use the screen
  /// the user actually pushed.
  final bool background;

  /// Called once the background page has finished its bridge handshake.
  final VoidCallback? onReady;

  static final Map<String, _MiniAppHostScreenState> _open = {};
  static final Map<String, _MiniAppHostScreenState> _preparing = {};

  /// Whether a host screen for [miniAppId] is currently mounted.
  static bool isOpen(String miniAppId) => _open.containsKey(miniAppId);

  /// Whether [miniAppId] is booting off-screen.
  static bool isPreparing(String miniAppId) =>
      _preparing.containsKey(miniAppId);

  /// Parks a background page so the screen that is opening can take it.
  /// The callback runs before the opener's own frame callback.
  static void scheduleHandoff(String miniAppId) {
    final state = _preparing[miniAppId];
    if (state == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      state._releaseToRegistry();
    });
  }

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
    this.background = false,
    this.onReady,
    required this.config,
  });

  @override
  State<MiniAppHostScreen> createState() => _MiniAppHostScreenState();
}

class _MiniAppHostScreenState extends State<MiniAppHostScreen>
    with WidgetsBindingObserver {
  late final _host = MiniAppHostController(widget.miniApp);
  InAppWebViewController? _webViewController;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  late var _linkPolicy = ExternalLinkPolicy(Uri.parse(widget.miniApp.url));

  // Serves the installed offline bundle; null when loading from the URL.
  MiniAppBundleServer? _bundleServer;
  bool _launchResolved = false;
  late BridgeOriginPolicy _bridgePolicy;

  UserScript? _bundleFetchScript;
  UserScript? _fontScript;

  /// Requests to Google's font CDN are answered from the pack.
  bool _fontsFromPack = false;

  /// Opened from the copy on the phone although there is internet
  /// ([SuperAppOffline.openInstalled]), so the URL is there to fall back on.
  bool _keptWhileOnline = false;

  /// The copy on the phone has started, and the store knows.
  bool _startNoted = false;
  late final _keptWatch = KeptCopyWatch(
    onSilent: () => unawaited(_leaveKeptCopy()),
  );

  /// Lets the WebView outlive this screen (see [SuperAppKeepAlive]); null
  /// when keep-alive is off.
  InAppWebViewKeepAlive? _keepAlive;

  /// Reattached to a kept-alive WebView: the page is already running, so it
  /// won't make the first bridge call that normally reveals it.
  bool _warm = false;

  /// Close must leave the mini app even when the WebView still has history.
  bool _closing = false;
  bool _backing = false;

  /// The mini app has been shown, so it is worth keeping alive.
  bool _shown = false;

  /// The open screen's context has been announced to waiting shell calls.
  bool _contextAnnounced = false;

  /// Mirrors the app bar's scrolled state so it survives keep-alive.
  bool _isScrolled = false;

  /// Bumped on an explicit reload so the WebView is created fresh. `loadUrl`
  /// on the existing view never re-runs the mini app's bridge handshake, so
  /// the host splash would stay up forever.
  int _webViewEpoch = 0;

  bool _handedOff = false;
  bool _readySent = false;

  Future<void> _resolveLaunch() async {
    // A reload meanwhile resolves again.
    final epoch = _webViewEpoch;
    bool current() => mounted && epoch == _webViewEpoch;
    final server = await SuperAppOffline.prepare(widget.miniApp);
    if (server == null &&
        !_isLocalDevServer &&
        !await SuperAppConnectivity.check()) {
      if (!current()) return;
      _host.loadFailed(context.samStrings.offlinePackMissing);
      setState(() {});
      return;
    }
    UserScript? fetchScript;
    if (server != null && server.origin.scheme == MiniAppBundleServer.scheme) {
      fetchScript = UserScript(
        source: await server.customSchemeFetchScript(),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      );
    }
    if (!current()) return;
    final online = SuperAppConnectivity.isOnline.value;
    var fontsFromPack = false;
    if (server != null) {
      // Online, the page gets the face it asks for: the pack's stands in for
      // every script, emoji too. And with no face to put in the pack (the
      // host ships none) a redirect would only break those requests.
      if (!online) {
        await _installPackFace(server.bundle.directory);
        fontsFromPack = _packFace != null;
      }
      if (!current()) return;
      BridgeDebugger.logLoad(
        widget.miniApp.name,
        'offline bundle ${server.bundle.version}',
        server.origin,
      );
    }
    setState(() {
      _bundleFetchScript = fetchScript;
      _fontsFromPack = fontsFromPack;
      _fontScript = fontsFromPack
          ? UserScript(
              source: _fontFetchScript,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            )
          : null;
      _keptWhileOnline = server != null && online;
      _applyLaunch(server);
    });
    // Off screen a page may be held back by the browser.
    if (_keptWhileOnline && !widget.background) _keptWatch.arm();
  }

  /// The copy on the phone does not start: opens the mini app from its URL.
  /// With an [error] the copy is broken; without one nothing was heard from
  /// it, which counts the second time in a row. A broken one is passed over
  /// online until a newer copy is in or a day has passed. Without internet the
  /// copy is all there is, so it is left alone.
  ///
  /// True when the page was replaced.
  Future<bool> _leaveKeptCopy({String? error}) async {
    final server = _bundleServer;
    if (server == null || !_keptWhileOnline) return false;
    if (!await SuperAppConnectivity.check()) return false;
    if (!mounted ||
        !identical(server, _bundleServer) ||
        _host.value.bridgeReady) {
      return false;
    }
    BridgeDebugger.logError(
      widget.miniApp.name,
      'the copy on the phone did not start',
      '${server.bundle.version}: ${error ?? 'no bridge call'}',
    );
    final store = SuperAppOffline.store;
    unawaited(
      error == null
          ? store.markSilent(server.bundle)
          : store.markBroken(server.bundle),
    );
    _keptWatch.stop();
    _keptWhileOnline = false;
    _bundleFetchScript = null;
    _fontScript = null;
    _fontsFromPack = false;
    _applyLaunch(null);
    _openFresh();
    return true;
  }

  void _applyLaunch(MiniAppBundleServer? server) {
    _bundleServer = server;
    _bridgePolicy = BridgeOriginPolicy([
      Uri.parse(widget.miniApp.url),
      ?server?.origin,
    ]);
    _launchResolved = true;
    _linkPolicy = ExternalLinkPolicy(
      Uri.parse(widget.miniApp.url),
      localOrigin: server?.origin,
    );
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
    await _deliverLaunchRouteUntilHandled();
  }

  String? _deliveredRoute;

  Future<void> _deliverLaunchRouteUntilHandled() async {
    final route = MiniAppDeepLink.normalizeRoute(widget.initialRoute);
    if (route == null || _deliveredRoute == route) return;
    for (var i = 0; i < 12; i++) {
      if (!mounted) return;
      if (await _navigate(route)) {
        _deliveredRoute = route;
        return;
      }
      await Future<void>.delayed(Duration(milliseconds: 80 * (i + 1)));
    }
    BridgeDebugger.logError(widget.miniApp.name, 'route not handled', route);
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

  /// Last bottom inset pushed to the mini app. `-1` forces the first push.
  double _bottomInsetSent = -1;

  // iOS reports window.open through both onCreateWindow and
  // shouldOverrideUrlLoading; only prompt once.
  bool _externalPromptOpen = false;

  /// Bottom inset the mini app should apply itself. Zero when this screen
  /// already keeps the WebView above the home indicator.
  double get _bottomInset {
    if (widget.bottom || !mounted) return 0;
    return MediaQuery.paddingOf(context).bottom;
  }

  /// The host's config plus what the shell itself knows (connectivity).
  AppConfig get _config => widget.config.copyWith(
    isOnline: SuperAppConnectivity.isOnline.value,
    bottomSafeArea: _bottomInset,
    launchRoute: MiniAppDeepLink.normalizeRoute(widget.initialRoute),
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

  /// Android reads the installed pack on the WebView thread. Going through
  /// Dart for every file blocks that thread, so the engine never starts.
  WebViewAssetLoader? _bundleAssetLoader() {
    final server = _bundleServer;
    if (server == null ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        server.origin.scheme != 'https') {
      return null;
    }
    return WebViewAssetLoader(
      domain: server.origin.host,
      pathHandlers: [
        InternalStoragePathHandler(
          path: server.assetPrefix,
          directory: server.bundle.directory.path,
        ),
      ],
    );
  }

  Uri _startUri() {
    final server = _bundleServer;
    final url =
        server?.startUrl(widget.miniApp.url) ?? Uri.parse(widget.miniApp.url);
    final route = MiniAppDeepLink.normalizeRoute(widget.initialRoute);
    if (route == null) return url;
    return url.replace(
      queryParameters: {...url.queryParameters, 'wl': route},
    );
  }

  Future<WebResourceResponse?> _serveIntercepted(WebUri url) async {
    final face = _packFace;
    if (_fontsFromPack && face != null && _isCdnFont(url)) {
      return WebResourceResponse(
        data: face,
        contentType: 'font/ttf',
        statusCode: 200,
        reasonPhrase: 'OK',
        headers: const {
          'Access-Control-Allow-Origin': '*',
          'Cache-Control': 'max-age=31536000',
        },
      );
    }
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

  void _pushHostMessage(HostMessage message) {
    const fn = EventsHandler.onHostMessage;
    final payload = jsonEncode(jsonEncode(message.event.toJson()));
    _webViewController?.sendToMiniApp(
      source: "typeof $fn === 'function' && $fn($payload)",
    );
  }

  void _pushCallAction(CallActionEvent event) {
    const fn = EventsHandler.onCallAction;
    final payload = jsonEncode(jsonEncode(event.toJson()));
    _webViewController?.sendToMiniApp(
      source: "typeof $fn === 'function' && $fn($payload)",
    );
  }

  Future<bool> _navigate(String route) async {
    final controller = _webViewController;
    if (controller == null) return false;
    const fn = EventsHandler.onNavigate;
    try {
      final handled = await controller.sendToMiniApp(
        source:
            '(function(route){try{if(typeof $fn!=="function")return false;$fn(route);return true;}catch(e){return false;}})(${jsonEncode(route)})',
      );
      return _jsTrue(handled);
    } catch (e) {
      BridgeDebugger.logError(widget.miniApp.name, 'navigate failed', e);
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _host.addListener(_onHostChanged);
    // The previous screen for this app parks its WebView in dispose, and
    // dispose runs after this initState. Taking now would miss it, start a
    // second page, and leave that page on the loading screen.
    final id = widget.miniApp.id;
    final replacing =
        !widget.background && MiniAppHostScreen._open.containsKey(id);
    final preparing =
        !widget.background && MiniAppHostScreen._preparing.containsKey(id);
    if (widget.background) {
      MiniAppHostScreen._preparing[id] = this;
    } else {
      MiniAppHostScreen._open[id] = this;
    }
    BridgeDebugger.opening(widget.miniApp.name);
    BridgeDebugger.enableWebContentsDebugging();
    SuperAppConnectivity.isOnline.addListener(_pushConfig);
    final refused = !isSecureUrl(Uri.tryParse(widget.miniApp.url))
        ? UnauthorizedReason.insecure
        : !widget.miniApp.meetsRequiredVersion
        ? UnauthorizedReason.version
        : null;
    if (refused != null) {
      KeepAliveRegistry.evict(widget.miniApp.id, refused.name);
      _host.refuse(refused);
      SuperAppOutbox.start();
      return;
    }
    if (preparing) MiniAppHostScreen.scheduleHandoff(id);
    if (replacing || preparing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _adoptParked(notify: true);
      });
    } else {
      _adoptParked(notify: false);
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
    _hostMessages = SuperAppMessages.messages
        .where((m) => m.miniAppId == widget.miniApp.id)
        .listen(_pushHostMessage);
  }

  StreamSubscription<OutboxChange>? _outboxChanges;
  StreamSubscription<CallActionEvent>? _callActions;
  StreamSubscription<HostMessage>? _hostMessages;

  bool _launchDeliveredOnVerify = false;

  void _onHostChanged() {
    _signalReady();
    if (_host.value.bridgeReady || _host.value.status is! Loading) {
      _keptWatch.stop();
    }
    final server = _bundleServer;
    if (_host.value.bridgeReady && server != null && !_startNoted) {
      _startNoted = true;
      unawaited(SuperAppOffline.store.markStarted(server.bundle));
    }
    // As soon as the bridge answers: the mini app may still be drawing its
    // first frame under the loading screen.
    final ready = _host.value.bridgeReady || _host.value.status is Verified;
    if (!ready || _launchDeliveredOnVerify) return;
    _launchDeliveredOnVerify = true;
    unawaited(_deliverLaunchRouteUntilHandled());
  }

  void _signalReady() {
    if (!widget.background || _handedOff || _readySent) return;
    if (_host.value.status is! Verified) return;
    _readySent = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _handedOff) return;
      widget.onReady?.call();
    });
  }

  /// Parks this background page and asks its owner to leave the tree.
  void _releaseToRegistry() {
    if (!mounted || _handedOff) return;
    _handedOff = true;
    _parkBackground();
    widget.onReady?.call();
  }

  bool _parkBackground() {
    final keepAlive = _keepAlive;
    if (keepAlive == null || _webViewController == null) return false;
    KeepAliveRegistry.pin(widget.miniApp.id);
    KeepAliveRegistry.park(
      ParkedMiniApp(
        miniApp: widget.miniApp,
        userId: widget.config.userId,
        keepAlive: keepAlive,
        bundleServer: _bundleServer,
        isScrolled: _isScrolled,
      ),
    );
    return true;
  }

  /// Reattaches a parked WebView, or starts a cold load when there isn't one.
  void _adoptParked({required bool notify}) {
    if (!mounted || _launchResolved || !widget.miniApp.meetsRequiredVersion) {
      return;
    }
    final keepAlive = SuperAppKeepAlive.enabled;
    final parked = keepAlive
        ? KeepAliveRegistry.take(widget.miniApp, widget.config.userId)
        : null;
    void apply() {
      // A parked page is reused even when this open names a route: the
      // route is delivered to the live page once it is reattached
      // (_resumeWarm), so opening the same mini app on another page (a
      // different shop) does not reload it.
      if (parked != null) {
        _warm = true;
        _keepAlive = parked.keepAlive;
        _isScrolled = parked.isScrolled;
        _applyLaunch(parked.bundleServer);
      } else if (keepAlive) {
        if (parked != null) {
          unawaited(KeepAliveRegistry.release(parked.keepAlive));
        }
        _keepAlive ??= InAppWebViewKeepAlive();
      }
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
    if (!_warm) _resolveLaunch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    state == AppLifecycleState.resumed
        ? _keptWatch.resume()
        : _keptWatch.pause();
    if (state != AppLifecycleState.resumed || !mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final controller = _webViewController;
    if (controller == null) return;
    // The incoming-call activity pauses every WebView. A page created while
    // that activity is up never runs its scripts, so the host stays on
    // "Loading" after the user answers. resume() is only implemented on
    // Android; on iOS it throws UnimplementedError before returning a Future.
    if (defaultTargetPlatform == TargetPlatform.android) {
      controller.resume().catchError((_) {});
    }
    if (_shown) _setVisible(true);
  }

  @override
  void didUpdateWidget(covariant MiniAppHostScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialRoute != widget.initialRoute) {
      _deliveredRoute = null;
      unawaited(_deliverLaunchRouteUntilHandled());
    }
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
    _host.removeListener(_onHostChanged);
    _keptWatch.stop();
    if (MiniAppHostScreen._open[widget.miniApp.id] == this) {
      MiniAppHostScreen._open.remove(widget.miniApp.id);
    }
    if (MiniAppHostScreen._preparing[widget.miniApp.id] == this) {
      MiniAppHostScreen._preparing.remove(widget.miniApp.id);
    }
    if (_handedOff) {
      _keepAlive = null;
      WidgetsBinding.instance.removeObserver(this);
      SuperAppConnectivity.isOnline.removeListener(_pushConfig);
      _outboxChanges?.cancel();
      _callActions?.cancel();
      _hostMessages?.cancel();
      _host.dispose();
      HostUiGate.notify();
      super.dispose();
      return;
    }
    if (widget.background && _parkBackground()) {
      _keepAlive = null;
      WidgetsBinding.instance.removeObserver(this);
      SuperAppConnectivity.isOnline.removeListener(_pushConfig);
      _outboxChanges?.cancel();
      _callActions?.cancel();
      _hostMessages?.cancel();
      _host.dispose();
      HostUiGate.notify();
      super.dispose();
      return;
    }
    final keepAlive = _keepAlive;
    final preserve =
        keepAlive != null &&
        _webViewController != null &&
        (!_isLocalDevServer || SuperAppCallSession.isActive(widget.miniApp.id));
    if (preserve) {
      KeepAliveRegistry.park(
        ParkedMiniApp(
          miniApp: widget.miniApp,
          userId: widget.config.userId,
          keepAlive: keepAlive,
          bundleServer: _bundleServer,
          isScrolled: _isScrolled,
        ),
      );
      if (_bundleServer == null &&
          !KeepAliveRegistry.isHeld(widget.miniApp.id)) {
        unawaited(SuperAppOffline.capture(widget.miniApp));
      }
    } else if (keepAlive != null) {
      unawaited(KeepAliveRegistry.release(keepAlive));
    }
    WidgetsBinding.instance.removeObserver(this);
    SuperAppConnectivity.isOnline.removeListener(_pushConfig);
    _outboxChanges?.cancel();
    _callActions?.cancel();
    _hostMessages?.cancel();
    _host.dispose();
    HostUiGate.notify();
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
  ///
  /// Where a copy on the phone may open online, that is decided again too: a
  /// newer one may be in, or someone reloads because this one is not right.
  void _reloadMiniApp() {
    if (!mounted) return;
    final again =
        SuperAppOffline.openInstalled != null &&
        widget.miniApp.meetsRequiredVersion;
    _keptWatch.stop();
    if (again) _keptWhileOnline = false;
    if (again) _launchResolved = false;
    _openFresh();
    if (again) unawaited(_resolveLaunch());
  }

  /// A new WebView in place of the one there.
  void _openFresh() {
    _startNoted = false;
    _warm = false;
    _initialLoadDone = false;
    _shown = false;
    _isScrolled = false;
    _webViewController = null;
    final stale = _keepAlive;
    _keepAlive = SuperAppKeepAlive.enabled ? InAppWebViewKeepAlive() : null;
    if (stale != null) unawaited(KeepAliveRegistry.release(stale));
    _host.showLoading();
    setState(() => _webViewEpoch++);
  }

  void _showInfo(MiniAppEntity miniApp) {
    final details = MiniAppInfoDetails(
      miniApp: miniApp,
      userId: widget.config.userId,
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
        userId: widget.config.userId,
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
          back: () => unawaited(_goBackOrExit()),
        ),
      );
    }
    return _defaultAppBar(context, miniApp);
  }

  bool _jsTrue(dynamic value) {
    if (value == true || value == 1) return true;
    if (value is String) {
      final text = value.trim().toLowerCase();
      return text == 'true' || text == '"true"';
    }
    return false;
  }

  Future<bool> _popMiniApp() async {
    final controller = _webViewController;
    if (controller == null) return false;
    const fn = EventsHandler.onBack;
    try {
      final handled = await controller.sendToMiniApp(
        source:
            '(function(){try{if(typeof $fn!=="function")return false;var r=$fn();return r===true||r===1||r==="true";}catch(e){return false;}})()',
      );
      return _jsTrue(handled);
    } catch (_) {
      return false;
    }
  }

  Future<void> _goBackOrExit() async {
    if (_closing || _backing) return;
    _backing = true;
    try {
      if (await _popMiniApp()) return;
      if (_host.value.canGoBack) {
        await _webViewController?.goBack();
        return;
      }
      _exit();
    } finally {
      _backing = false;
    }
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

  void _announceContext() {
    if (widget.background || _contextAnnounced) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _scaffoldKey.currentContext == null) return;
      _contextAnnounced = true;
      HostUiGate.notify();
    });
  }

  @override
  Widget build(BuildContext context) {
    _announceContext();
    final inset = _bottomInset;
    if (inset != _bottomInsetSent) {
      _bottomInsetSent = inset;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pushConfig();
      });
    }
    return ValueListenableBuilder<MiniAppHostState>(
      valueListenable: _host,
      builder: (context, state, _) {
        final overlayStatus = _displayStatus(state.status);
        final epoch = _webViewEpoch;
        return PopScope(
          canPop: widget.onExit == null && _closing,
          onPopInvokedWithResult: (bool didPop, result) async {
            if (didPop || _closing) return;
            await _goBackOrExit();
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
                // _webViewSafeArea(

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
                            // Lets the live URL tell WorkLane from a normal browser.
                            applicationNameForUserAgent: 'WorkLaneSuperApp',
                            javaScriptEnabled: true,
                            isInspectable: BridgeDebugger.enabled,
                            textZoom: 100,
                            webViewAssetLoader: _bundleAssetLoader(),
                            useShouldOverrideUrlLoading: true,
                            // Route target=_blank / window.open to onCreateWindow.
                            supportMultipleWindows: true,
                            javaScriptCanOpenWindowsAutomatically: true,
                            allowsInlineMediaPlayback: true,
                            mediaPlaybackRequiresUserGesture: false,
                            cacheMode: CacheMode.LOAD_NO_CACHE,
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
                            ?_fontScript,
                            ?_bundleFetchScript,
                            if (kDebugMode) WebUserEvents.permissionsStandIn,
                            WebUserEvents.hostMarker(
                              hostId: SuperAppHost.id,
                              launchRoute: MiniAppDeepLink.normalizeRoute(
                                widget.initialRoute,
                              ),
                            ),
                            ...WebUserEvents.all,
                            WebUserEvents.firstFrame,
                            WebUserEvents.scrollTracking(
                              sendDeltas: widget.onPageScrolled != null,
                            ),
                          ]),

                          initialUrlRequest: _warm
                              ? null
                              : URLRequest(url: WebUri(_startUri().toString())),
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
                              handlerName: 'setCallSpeaker',
                              callback: (args) {
                                final on =
                                    args.isNotEmpty && args.first == true;
                                unawaited(SuperAppCalls.setSpeaker(on));
                              },
                            );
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

                            controller.addJavaScriptHandler(
                              handlerName: EventsHandler.onFirstFrame,
                              callback: (_) {
                                // Not one from the page before a reload.
                                if (identical(
                                  controller,
                                  _webViewController,
                                )) {
                                  _host.firstFrameDrawn();
                                }
                              },
                            );

                            _host.initializeBridge(
                              controller,
                              () => _config,
                              waitForFirstFrame: !_warm && !widget.background,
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
                          onProgressChanged: (controller, progress) {
                            if (_warm) return;
                            _host.reportLoadProgress(progress);
                          },
                          onLoadStart: (controller, url) {
                            if (_warm) return;
                            if (epoch == _webViewEpoch) {
                              _keptWatch.loadStarted();
                            }
                            _setScrolled(false);
                            BridgeDebugger.logLoad(
                              widget.miniApp.name,
                              'load start',
                              url,
                            );
                          },
                          onLoadStop: (controller, url) {
                            _initialLoadDone = true;
                            if (!_warm) _host.markPageLoaded();
                            BridgeDebugger.logLoad(
                              widget.miniApp.name,
                              'load stop',
                              url,
                            );
                          },
                          onReceivedError: (controller, request, error) async {
                            BridgeDebugger.logError(
                              widget.miniApp.name,
                              'load error ${error.type}',
                              '${request.url} ${error.description}',
                            );
                            // Flutter web (CanvasKit, fonts) often 404s a
                            // subresource on the first open. Retry then works
                            // because those files are cached. Only the document
                            // failing should fail the mini app.
                            if (request.isForMainFrame == false) return;
                            if (_host.value.status is Verified ||
                                _host.value.bridgeReady) {
                              return;
                            }
                            // Not from the page before a reload.
                            if (epoch != _webViewEpoch) return;
                            if (await _leaveKeptCopy(error: error.description)) {
                              return;
                            }
                            if (epoch != _webViewEpoch ||
                                _host.value.bridgeReady) {
                              return;
                            }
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
                // ),
                if (overlayStatus is! Verified)
                  Positioned.fill(
                    child: _buildStatusOverlay(
                      overlayStatus,
                      widget.miniApp,
                      state,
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

  // Widget _webViewSafeArea(Widget child) {
  //   final rtl = Directionality.of(context) == TextDirection.rtl;
  //   return child;
  // }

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

  Widget _buildStatusOverlay(
    MiniAppStatus status,
    MiniAppEntity miniApp,
    MiniAppHostState state,
  ) {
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
            ui.buildLoading(
              context,
              miniApp,
              progress: state.pageLoaded ? 0.9 : state.loadProgress * 0.9,
              starting: state.pageLoaded,
            );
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
