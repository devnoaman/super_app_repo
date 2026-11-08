import 'package:super_app_common/super_app_common.dart';

import '../../ui/super_app_manager_ui.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

class ScanQrHandler extends CapabilityHandler<void, String> {
  const ScanQrHandler();

  @override
  ShellCapability<void, String> get capability => Capabilities.scanQr;

  @override
  Future<String?> handle(ShellContext ctx, void request) async {
    final host = await ctx.openContext();
    return SuperAppManagerUi.of(host, listen: false).promptScanQr(host);
  }
}
