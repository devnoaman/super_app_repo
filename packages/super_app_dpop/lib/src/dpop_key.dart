import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:jose/jose.dart';

import 'messages.g.dart';

/// An ES256 key that signs DPoP proofs.
abstract interface class DpopKey {
  /// The public key as a JWK: `kty`, `crv`, `x`, `y`. Never the private part.
  Map<String, String> get publicJwk;

  /// ES256 signature of [input] as raw `r || s` (64 bytes).
  Future<Uint8List> sign(Uint8List input);
}

/// RFC 7638 thumbprint of [key]: what the server stores as `cnf.jkt` to tie
/// a token to this key.
String dpopThumbprint(DpopKey key) {
  final jwk = key.publicJwk;
  final canonical =
      '{"crv":"${jwk['crv']}","kty":"${jwk['kty']}","x":"${jwk['x']}","y":"${jwk['y']}"}';
  return _b64(sha256.convert(utf8.encode(canonical)).bytes);
}

/// Why the device key could not be used.
enum DeviceKeyErrorCode {
  /// No Secure Enclave / Keystore hardware (iOS simulator, web, desktop,
  /// very old phone).
  noHardware,

  /// The key is gone: app reinstalled, phone restored, or key deleted.
  /// The session bound to it is unusable; the user must sign in again.
  keyLost,

  failed,
}

class DeviceKeyException implements Exception {
  const DeviceKeyException(this.code, this.message);
  final DeviceKeyErrorCode code;
  final String message;
  @override
  String toString() => 'DeviceKeyException(${code.name}): $message';
}

/// The phone's hardware key. Create it once at sign-in, load it afterwards.
class DeviceDpopKey implements DpopKey {
  DeviceDpopKey._(this.alias, DeviceKeyInfo info, this._api)
    : publicJwk = Map.unmodifiable({
        'kty': 'EC',
        'crv': 'P-256',
        'x': info.x,
        'y': info.y,
      }),
      securityLevel = info.securityLevel;

  static const defaultAlias = 'gudea_session';

  final String alias;
  final DeviceKeyApi _api;

  @override
  final Map<String, String> publicJwk;

  /// `secure_enclave`, `strongbox` or `tee`.
  final String securityLevel;

  /// The stored key, or null when there is none (first sign-in, or the key
  /// was lost).
  static Future<DeviceDpopKey?> load({
    String alias = defaultAlias,
    DeviceKeyApi? api,
  }) async {
    final a = api ?? DeviceKeyApi();
    final info = await _guard(() => a.getKey(alias));
    return info == null ? null : DeviceDpopKey._(alias, info, a);
  }

  /// A new key, replacing the old one. Call it right before sign-in: the
  /// server binds the new session to this key.
  static Future<DeviceDpopKey> create({
    String alias = defaultAlias,
    DeviceKeyApi? api,
  }) async {
    final a = api ?? DeviceKeyApi();
    final info = await _guard(() => a.createKey(alias));
    return DeviceDpopKey._(alias, info, a);
  }

  @override
  Future<Uint8List> sign(Uint8List input) =>
      _guard(() => _api.sign(alias, input));

  /// Deletes the key, e.g. on sign-out.
  Future<void> delete() => _guard(() => _api.deleteKey(alias));

  static Future<T> _guard<T>(Future<T> Function() call) async {
    // A browser has no Secure Enclave / Keystore (and no native plugin).
    if (kIsWeb) {
      throw const DeviceKeyException(
        DeviceKeyErrorCode.noHardware,
        'No device key on the web',
      );
    }
    try {
      return await call();
    } on MissingPluginException catch (e) {
      // Desktop, or a platform without this plugin.
      throw DeviceKeyException(
        DeviceKeyErrorCode.noHardware,
        e.message ?? 'No device key plugin',
      );
    } on PlatformException catch (e) {
      throw DeviceKeyException(switch (e.code) {
        'no_hardware' => DeviceKeyErrorCode.noHardware,
        'key_not_found' => DeviceKeyErrorCode.keyLost,
        _ => DeviceKeyErrorCode.failed,
      }, e.message ?? e.code);
    }
  }
}

/// A key kept in app memory. For tests, the test backends and the iOS
/// simulator only: a copied app can copy this key, so never ship it as the
/// session key.
class SoftwareDpopKey implements DpopKey {
  SoftwareDpopKey([JsonWebKey? key]) : _key = key ?? JsonWebKey.generate('ES256');

  final JsonWebKey _key;

  @override
  Map<String, String> get publicJwk => {
    for (final e in _key.toJson().entries)
      if (const {'kty', 'crv', 'x', 'y'}.contains(e.key)) e.key: e.value as String,
  };

  @override
  Future<Uint8List> sign(Uint8List input) async =>
      Uint8List.fromList(_key.sign(input, algorithm: 'ES256'));
}

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
