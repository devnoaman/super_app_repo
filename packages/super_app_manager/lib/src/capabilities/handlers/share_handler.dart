import 'package:share_plus/share_plus.dart';
import 'package:super_app_common/super_app_common.dart';

import '../../utils/app_files.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

class ShareHandler extends CapabilityHandler<ShareRequest, void> {
  const ShareHandler();

  @override
  ShellCapability<ShareRequest, void> get capability => Capabilities.share;

  @override
  Future<void> handle(ShellContext ctx, ShareRequest request) async {
    final bytes = request.bytes;
    final fileName = request.fileName;
    if (bytes != null && fileName != null) {
      final file = await saveToTempFiles(fileName, bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: request.mimeType)],
          text: request.text.isEmpty ? null : request.text,
          subject: request.subject,
        ),
      );
    } else {
      await SharePlus.instance.share(
        ShareParams(text: request.text, subject: request.subject),
      );
    }
  }
}
