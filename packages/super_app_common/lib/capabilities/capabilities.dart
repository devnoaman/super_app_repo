import 'dart:convert';
import 'dart:typed_data';

import 'auth.dart';
import 'drafts.dart';
import 'outbox.dart';
import 'shell_capability.dart';

/// Where [Capabilities.pickImage] takes the image from.
enum ImagePickSource { gallery, camera }

class PickImageRequest {
  const PickImageRequest({this.source = ImagePickSource.gallery});
  final ImagePickSource source;

  Map<String, Object?> toJson() => {'source': source.name};

  factory PickImageRequest.fromJson(Object? json) {
    final map = json is Map ? json : const {};
    return PickImageRequest(
      source:
          ImagePickSource.values.asNameMap()[map['source']] ??
          ImagePickSource.gallery,
    );
  }
}

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);
  final double latitude;
  final double longitude;

  Map<String, Object?> toJson() => {'lat': latitude, 'lng': longitude};

  factory GeoPoint.fromJson(Object? json) {
    final map = json as Map;
    return GeoPoint(
      (map['lat'] as num).toDouble(),
      (map['lng'] as num).toDouble(),
    );
  }

  @override
  String toString() => 'GeoPoint($latitude, $longitude)';
}

class SaveFileRequest {
  const SaveFileRequest({required this.fileName, required this.bytes});
  final String fileName;
  final Uint8List bytes;

  Map<String, Object?> toJson() => {
    'fileName': fileName,
    'bytes': base64Encode(bytes),
  };

  factory SaveFileRequest.fromJson(Object? json) {
    final map = json as Map;
    return SaveFileRequest(
      fileName: map['fileName'] as String? ?? 'file',
      bytes: base64Decode(map['bytes'] as String),
    );
  }
}

class ShareRequest {
  const ShareRequest({
    required this.text,
    this.subject,
    this.mimeType,
    this.fileName,
    this.bytes,
  });
  final String text;
  final String? subject;
  final String? mimeType;
  final String? fileName;
  final Uint8List? bytes;

  Map<String, Object?> toJson() => {
    'text': text,
    'subject': subject,
    'mimeType': mimeType,
    'fileName': fileName,
    'bytes': bytes == null ? null : base64Encode(bytes!),
  };

  factory ShareRequest.fromJson(Object? json) {
    final map = json as Map;
    final bytes = map['bytes'] as String?;
    return ShareRequest(
      text: map['text'] as String? ?? '',
      subject: map['subject'] as String?,
      mimeType: map['mimeType'] as String?,
      fileName: map['fileName'] as String?,
      bytes: bytes == null ? null : base64Decode(bytes),
    );
  }
}

Object? _none(Object? _) => null;
void _ignore(Object? _) {}

/// Every capability the shell offers. Adding one = add an entry here, a
/// `CapabilityHandler` in super_app_manager, and (optionally) a shortcut in
/// `ShellOperations` (super_app_bridge).
abstract final class Capabilities {
  /// Returns the picked image as base64.
  static final pickImage = ShellCapability<PickImageRequest, String>(
    name: 'pickImage',
    permission: 'camera',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: PickImageRequest.fromJson,
    encodeResult: (r) => r,
    decodeResult: (json) => json as String,
  );

  /// Returns the scanned QR / barcode content.
  static final scanQr = ShellCapability<void, String>(
    name: 'scanQr',
    permission: 'scan',
    encodeRequest: (_) => null,
    decodeRequest: _ignore,
    encodeResult: (r) => r,
    decodeResult: (json) => json as String,
  );

  static final pickLocation = ShellCapability<void, GeoPoint>(
    name: 'pickLocation',
    permission: 'location',
    encodeRequest: (_) => null,
    decodeRequest: _ignore,
    encodeResult: (r) => r.toJson(),
    decodeResult: GeoPoint.fromJson,
  );

  static final saveFile = ShellCapability<SaveFileRequest, void>(
    name: 'saveFile',
    permission: 'fileSave',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: SaveFileRequest.fromJson,
    encodeResult: _none,
    decodeResult: _ignore,
    nullResultIsCancel: false,
  );

  static final share = ShellCapability<ShareRequest, void>(
    name: 'share',
    permission: 'share',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: ShareRequest.fromJson,
    encodeResult: _none,
    decodeResult: _ignore,
    nullResultIsCancel: false,
  );

  /// Returns whether the URI was opened.
  static final launchUri = ShellCapability<Uri, bool>(
    name: 'launchUri',
    permission: 'uri',
    encodeRequest: (r) => r.toString(),
    decodeRequest: (json) => Uri.parse(json as String),
    encodeResult: (r) => r,
    decodeResult: (json) => json as bool,
  );

  // ─── Drafts ───────────────────────────────────────────────────────────────
  // Stored by the host, scoped to the current user and the calling mini app.

  static final saveDraft = ShellCapability<SaveDraftRequest, DraftInfo>(
    name: 'saveDraft',
    permission: 'drafts',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: SaveDraftRequest.fromJson,
    encodeResult: (r) => r.toJson(),
    decodeResult: DraftInfo.fromJson,
  );

  /// Returns null when there is no such draft.
  static final getDraft = ShellCapability<DraftRef, Draft?>(
    name: 'getDraft',
    permission: 'drafts',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: DraftRef.fromJson,
    encodeResult: (r) => r?.toJson(),
    decodeResult: (json) => json == null ? null : Draft.fromJson(json),
    nullResultIsCancel: false,
  );

  /// Lists drafts of one service, or of every service when null. Newest
  /// first.
  static final listDrafts = ShellCapability<String?, List<DraftInfo>>(
    name: 'listDrafts',
    permission: 'drafts',
    encodeRequest: (service) => {'service': service},
    decodeRequest: (json) => (json as Map?)?['service'] as String?,
    encodeResult: (r) => [for (final d in r) d.toJson()],
    decodeResult: (json) => [
      for (final d in json as List) DraftInfo.fromJson(d),
    ],
  );

  /// Returns whether a draft was deleted.
  static final deleteDraft = ShellCapability<DraftRef, bool>(
    name: 'deleteDraft',
    permission: 'drafts',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: DraftRef.fromJson,
    encodeResult: (r) => r,
    decodeResult: (json) => json as bool,
  );

  /// Deletes drafts of one service, or of every service when null. Returns
  /// how many were deleted.
  static final clearDrafts = ShellCapability<String?, int>(
    name: 'clearDrafts',
    permission: 'drafts',
    encodeRequest: (service) => {'service': service},
    decodeRequest: (json) => (json as Map?)?['service'] as String?,
    encodeResult: (r) => r,
    decodeResult: (json) => (json as num).toInt(),
  );

  /// Sends now when possible, otherwise queues; returns the item's state.
  static final enqueueRequest = ShellCapability<OutboxRequest, OutboxItem>(
    name: 'enqueueRequest',
    permission: 'outbox',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: OutboxRequest.fromJson,
    encodeResult: (r) => r.toJson(),
    decodeResult: OutboxItem.fromJson,
  );

  /// Items of the calling mini app, optionally of one service, oldest first.
  static final listOutbox = ShellCapability<String?, List<OutboxItem>>(
    name: 'listOutbox',
    permission: 'outbox',
    encodeRequest: (service) => {'service': service},
    decodeRequest: (json) => (json as Map?)?['service'] as String?,
    encodeResult: (r) => [for (final i in r) i.toJson()],
    decodeResult: (json) => [
      for (final i in json as List) OutboxItem.fromJson(i),
    ],
  );

  /// Cancels a pending item or clears a finished one.
  static final removeOutboxItem = ShellCapability<String, bool>(
    name: 'removeOutboxItem',
    permission: 'outbox',
    encodeRequest: (id) => {'id': id},
    decodeRequest: (json) => (json as Map)['id'] as String,
    encodeResult: (r) => r,
    decodeResult: (json) => json as bool,
  );

  /// Sends pending items now, ignoring their backoff. Returns how many
  /// are still pending afterwards.
  static final flushOutbox = ShellCapability<String?, int>(
    name: 'flushOutbox',
    permission: 'outbox',
    encodeRequest: (service) => {'service': service},
    decodeRequest: (json) => (json as Map?)?['service'] as String?,
    encodeResult: (r) => r,
    decodeResult: (json) => (json as num).toInt(),
  );

  // ─── Sign-in (SSO) ────────────────────────────────────────────────────────
  // The user is signed in to the shell; these never show a login screen,
  // only a one-time consent sheet per mini app and set of scopes.

  /// A one-time code for the mini app's backend to exchange.
  static final authorize = ShellCapability<AuthRequest, AuthCode>(
    name: 'authorize',
    permission: 'auth',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: AuthRequest.fromJson,
    encodeResult: (r) => r.toJson(),
    decodeResult: AuthCode.fromJson,
  );

  /// A short-lived token for the mini app's own API, for mini apps without
  /// a backend of their own. Cached by the shell until shortly before it
  /// expires.
  static final getAccessToken = ShellCapability<AuthRequest, AccessToken>(
    name: 'getAccessToken',
    permission: 'auth',
    encodeRequest: (r) => r.toJson(),
    decodeRequest: AuthRequest.fromJson,
    encodeResult: (r) => r.toJson(),
    decodeResult: AccessToken.fromJson,
  );

  static final List<ShellCapability<dynamic, dynamic>> all = [
    pickImage,
    scanQr,
    pickLocation,
    saveFile,
    share,
    launchUri,
    saveDraft,
    getDraft,
    listDrafts,
    deleteDraft,
    clearDrafts,
    enqueueRequest,
    listOutbox,
    removeOutboxItem,
    flushOutbox,
    authorize,
    getAccessToken,
  ];
}
