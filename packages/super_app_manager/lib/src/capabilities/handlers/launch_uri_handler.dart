import 'package:super_app_common/super_app_common.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/super_app_manager_ui.dart';
import '../../utils/launch_uri_policy.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

class LaunchUriHandler extends CapabilityHandler<Uri, bool> {
  const LaunchUriHandler({this.launch = launchUrl});

  /// Replaced in tests.
  final Future<bool> Function(Uri uri) launch;

  @override
  ShellCapability<Uri, bool> get capability => Capabilities.launchUri;

  @override
  Future<bool?> handle(ShellContext ctx, Uri request) async {
    final app = ctx.miniApp;
    // Standalone: the mini app is the app, and opens its own links.
    if (app == null) return launch(request);
    switch (LaunchUriPolicy.decide(request)) {
      case LaunchUriDecision.refuse:
        throw ShellException(
          ShellErrorCode.permissionDenied,
          'Mini apps cannot open "${request.scheme}" links',
        );
      case LaunchUriDecision.confirm:
        final host = await ctx.openContext();
        final ui = SuperAppManagerUi.of(host, listen: false);
        if (!await ui.confirmExternalLink(host, app, request)) return null;
      case LaunchUriDecision.open:
        break;
    }
    return launch(request);
  }
}
