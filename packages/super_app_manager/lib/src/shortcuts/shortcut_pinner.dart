import 'dart:typed_data';

/// What [ShortcutPinner.pin] did.
enum ShortcutPinResult {
  /// The OS accepted the request (Android pin dialog, or iOS quick action).
  pinned,

  /// This device / launcher cannot pin Home Screen shortcuts.
  unsupported,

  /// The user dismissed the system sheet.
  canceled,

  /// Native code failed.
  failed,
}

/// OS (or test) backend that pins a mini app to the Home Screen.
abstract class ShortcutPinner {
  Future<ShortcutPinResult> pin({
    required String id,
    required String name,
    required int color,
    required String uri,
    Uint8List? iconBytes,
  });

  /// Mini app id from a shortcut that launched the process, if any.
  Future<String?> takePendingLaunch();
}

/// Records pin requests without talking to the OS.
class InMemoryShortcutPinner implements ShortcutPinner {
  final pinned = <({String id, String name, String uri})>[];
  String? launchedWith;

  @override
  Future<ShortcutPinResult> pin({
    required String id,
    required String name,
    required int color,
    required String uri,
    Uint8List? iconBytes,
  }) async {
    pinned.add((id: id, name: name, uri: uri));
    return ShortcutPinResult.pinned;
  }

  @override
  Future<String?> takePendingLaunch() async {
    final id = launchedWith;
    launchedWith = null;
    return id;
  }
}
