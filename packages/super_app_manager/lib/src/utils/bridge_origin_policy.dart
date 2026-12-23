import 'dart:convert';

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

  /// [source] wrapped so it only runs while the page is one of [origins].
  /// Checked inside the page, in the same step as the push, so a navigation
  /// in between can't hand the data to another site.
  String guard(String source) {
    final here = [
      for (final origin in origins)
        "location.protocol+'//'+location.host.toLowerCase()===${jsonEncode(origin)}",
    ].join('||');
    return '($here)&&($source)';
  }

  /// `scheme://host[:port]`. [Uri.origin] throws for non-http schemes such as
  /// the iOS offline bundle's `miniapp://`.
  static String originOf(Uri uri) =>
      '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
}
