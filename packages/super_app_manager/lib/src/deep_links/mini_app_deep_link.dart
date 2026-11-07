import 'package:super_app_manager/src/host/super_app_host.dart';

/// A link into a mini app: which one, and optionally where inside it.
///
/// Accepted forms (the `m` segment marks a mini app link):
/// - `<scheme>://m/<miniAppId>/<route...>?<query>#<fragment>`
/// - `https://<host>/m/<miniAppId>/<route...>` for a host in `hosts`
///   (universal / app links).
/// - `<scheme>://s/<miniAppId>` for a Home Screen shortcut ([fromShortcut]).
///   That host is never a mini-app route.
///
/// The route is only ever a path inside the mini app, never a URL, so a link
/// cannot make the WebView load another site.
class MiniAppDeepLink {
  const MiniAppDeepLink(
    this.miniAppId, [
    this.route,
  ]) : fromShortcut = false;

  const MiniAppDeepLink.shortcut(this.miniAppId)
    : route = null,
      fromShortcut = true;

  final String miniAppId;

  /// A path starting with `/` (with query / fragment), or null for the mini
  /// app's start page.
  final String? route;

  /// True when this came from a Home Screen shortcut (`s` host), not an
  /// in-mini-app deep link.
  final bool fromShortcut;

  static const _marker = 'm';
  static const shortcutHost = 's';
  static const maxRouteLength = 2048;

  /// URI a Home Screen shortcut should open: `<scheme>://s/<miniAppId>`.
  static Uri shortcutUri(String miniAppId, {String? scheme}) => Uri(
    scheme: scheme ?? SuperAppHost.deepLinkScheme,
    host: shortcutHost,
    pathSegments: [miniAppId],
  );

  /// [scheme] and [hosts] default to [SuperAppHost.deepLinkScheme] and
  /// [SuperAppHost.deepLinkHosts].
  static MiniAppDeepLink? parse(
    Uri link, {
    String? scheme,
    Set<String>? hosts,
  }) {
    scheme ??= SuperAppHost.deepLinkScheme;
    hosts ??= SuperAppHost.deepLinkHosts;
    if (link.scheme == scheme && link.host == shortcutHost) {
      final id = link.pathSegments.where((s) => s.isNotEmpty).firstOrNull;
      if (id == null || id.isEmpty) return null;
      return MiniAppDeepLink.shortcut(Uri.decodeComponent(id));
    }
    final List<String> segments;
    if (link.scheme == scheme && link.host == _marker) {
      segments = link.pathSegments;
    } else if (link.scheme == 'https' &&
        hosts.contains(link.host) &&
        link.pathSegments.firstOrNull == _marker) {
      segments = link.pathSegments.skip(1).toList();
    } else {
      return null;
    }
    final id = segments.firstOrNull;
    if (id == null || id.isEmpty) return null;

    final rest = segments.skip(1).where((s) => s.isNotEmpty);
    final route = Uri(
      path: '/${rest.map(Uri.encodeComponent).join('/')}',
      query: link.hasQuery ? link.query : null,
      fragment: link.hasFragment ? link.fragment : null,
    ).toString();
    return MiniAppDeepLink(id, route == '/' ? null : normalizeRoute(route));
  }

  /// [route] if it is a safe in-app path (`/settings?tab=1`), else null.
  /// Rejects URLs, protocol-relative `//host` paths and control characters.
  static String? normalizeRoute(String? route) {
    if (route == null) return null;
    final value = route.trim();
    if (value.isEmpty ||
        value.length > maxRouteLength ||
        !value.startsWith('/') ||
        value.startsWith('//') ||
        value.contains(RegExp(r'[\x00-\x1f\x7f\\]'))) {
      return null;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    return value;
  }

  @override
  bool operator ==(Object other) =>
      other is MiniAppDeepLink &&
      other.miniAppId == miniAppId &&
      other.route == route &&
      other.fromShortcut == fromShortcut;

  @override
  int get hashCode => Object.hash(miniAppId, route, fromShortcut);

  @override
  String toString() =>
      'MiniAppDeepLink($miniAppId, $route, fromShortcut: $fromShortcut)';
}
