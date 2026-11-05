import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Which frames may call the bridge: only a mini app's main frame, served from
/// its catalog URL or its installed offline bundle. Iframes (ads, maps, embeds)
/// and pages the WebView navigated to elsewhere get no bridge access.
class BridgeOriginPolicy {
  BridgeOriginPolicy(Iterable<Uri> sources)
    : origins = {for (final uri in sources) originOf(uri)};

  final Set<String> origins;

  static final Expando<BridgeOriginPolicy> _policies = Expando(
    'bridgeOriginPolicy',
  );

  /// Regexes for [InAppWebViewSettings.javaScriptHandlersOriginAllowList].
  /// Anchored because iOS searches them as substrings (Android matches whole).
  Set<String> get patterns => {
    for (final origin in origins) '^${RegExp.escape(origin)}\$',
  };

  bool allows(JavaScriptHandlerFunctionData data) =>
      data.isMainFrame && origins.contains(originOf(data.origin));

  void attach(InAppWebViewController controller) =>
      _policies[controller] = this;

  static BridgeOriginPolicy? of(InAppWebViewController controller) =>
      _policies[controller];

  /// `scheme://host[:port]`. [Uri.origin] throws for non-http schemes such as
  /// the iOS offline bundle's `miniapp://`.
  static String originOf(Uri uri) =>
      '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
}
