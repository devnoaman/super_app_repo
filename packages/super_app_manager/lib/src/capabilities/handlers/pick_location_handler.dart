import 'package:super_app_common/super_app_common.dart';

import '../../ui/super_app_manager_ui.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

class PickLocationHandler extends CapabilityHandler<void, GeoPoint> {
  const PickLocationHandler();

  @override
  ShellCapability<void, GeoPoint> get capability => Capabilities.pickLocation;

  @override
  Future<GeoPoint?> handle(ShellContext ctx, void request) async {
    final host = await ctx.openContext();
    return SuperAppManagerUi.of(host, listen: false).promptPickLocation(host);
  }
}
