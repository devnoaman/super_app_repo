import 'package:super_app_common/super_app_common.dart';

import '../../ui/super_app_manager_ui.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

class SaveFileHandler extends CapabilityHandler<SaveFileRequest, void> {
  const SaveFileHandler();

  @override
  ShellCapability<SaveFileRequest, void> get capability =>
      Capabilities.saveFile;

  @override
  Future<void> handle(ShellContext ctx, SaveFileRequest request) async {
    final saved = await ctx.ui.promptSaveFile(
      ctx.requireContext,
      SaveFileDetails(
        miniApp: ctx.miniApp,
        suggestedFileName: request.fileName,
        bytes: request.bytes,
      ),
    );
    if (!saved) throw const ShellException(ShellErrorCode.cancelled);
  }
}
