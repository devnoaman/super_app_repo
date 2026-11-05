import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:super_app_common/super_app_common.dart';

import '../capability_handler.dart';
import '../shell_context.dart';

class PickImageHandler extends CapabilityHandler<PickImageRequest, String> {
  PickImageHandler({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  ShellCapability<PickImageRequest, String> get capability =>
      Capabilities.pickImage;

  @override
  Future<String?> handle(ShellContext ctx, PickImageRequest request) async {
    final image = await _picker.pickImage(
      source: switch (request.source) {
        ImagePickSource.gallery => ImageSource.gallery,
        ImagePickSource.camera => ImageSource.camera,
      },
      maxWidth: 1024,
      imageQuality: 80,
    );
    if (image == null) return null;
    return base64Encode(await image.readAsBytes());
  }
}
