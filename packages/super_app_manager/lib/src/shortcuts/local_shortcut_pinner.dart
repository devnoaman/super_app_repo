import 'package:flutter/services.dart';

import 'shortcut_pinner.dart';

/// MethodChannel to this plugin's Android / iOS / macOS pin implementation.
class LocalShortcutPinner implements ShortcutPinner {
  LocalShortcutPinner({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'super_app_manager/shortcuts';
  final MethodChannel _channel;

  @override
  Future<ShortcutPinResult> pin({
    required String id,
    required String name,
    required int color,
    required String uri,
    Uint8List? iconBytes,
  }) async {
    try {
      final result = await _channel.invokeMethod<String>('pin', {
        'id': id,
        'name': name,
        'color': color,
        'uri': uri,
        'icon': iconBytes,
      });
      return ShortcutPinResult.values.asNameMap()[result] ??
          ShortcutPinResult.failed;
    } on MissingPluginException {
      return ShortcutPinResult.unsupported;
    } on PlatformException {
      return ShortcutPinResult.failed;
    }
  }

  @override
  Future<String?> takePendingLaunch() async {
    try {
      return await _channel.invokeMethod<String>('takePendingLaunch');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
