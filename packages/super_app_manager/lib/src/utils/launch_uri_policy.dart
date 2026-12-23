import '../deep_links/mini_app_deep_link.dart';
import '../host/super_app_host.dart';

enum LaunchUriDecision {
  open,

  /// Another app, or another mini app: ask the user first.
  confirm,
  refuse,
}

/// What a mini app may open with `launchUri`, once the user allowed `uri`.
abstract final class LaunchUriPolicy {
  static const _open = {
    'https', 'http', 'mailto', 'tel', 'sms', 'geo', 'maps', //
  };

  /// Never links: they run code, or read files and other apps' data.
  static const _refuse = {
    '', 'javascript', 'data', 'file', 'content', 'blob', 'about', 'intent', //
    'android-app', 'filesystem', 'view-source',
  };

  static LaunchUriDecision decide(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (_refuse.contains(scheme)) return LaunchUriDecision.refuse;
    final ours =
        scheme == SuperAppHost.deepLinkScheme.toLowerCase() ||
        MiniAppDeepLink.parse(uri) != null;
    return _open.contains(scheme) && !ours
        ? LaunchUriDecision.open
        : LaunchUriDecision.confirm;
  }
}
