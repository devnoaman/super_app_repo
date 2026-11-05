import 'package:super_app_common/super_app_common.dart';

import '../capability_handler.dart';
import '../shell_context.dart';

class PickLocationHandler extends CapabilityHandler<void, GeoPoint> {
  const PickLocationHandler();

  @override
  ShellCapability<void, GeoPoint> get capability => Capabilities.pickLocation;

  @override
  Future<GeoPoint?> handle(ShellContext ctx, void request) =>
      ctx.ui.promptPickLocation(ctx.requireContext);
}
