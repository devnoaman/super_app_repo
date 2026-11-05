import 'package:super_app_common/super_app_common.dart';
import 'package:url_launcher/url_launcher.dart';

import '../capability_handler.dart';
import '../shell_context.dart';

class LaunchUriHandler extends CapabilityHandler<Uri, bool> {
  const LaunchUriHandler();

  @override
  ShellCapability<Uri, bool> get capability => Capabilities.launchUri;

  @override
  Future<bool> handle(ShellContext ctx, Uri request) => launchUrl(request);
}
