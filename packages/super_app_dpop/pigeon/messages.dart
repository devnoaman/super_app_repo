import 'package:pigeon/pigeon.dart';

// Run `dart run pigeon --input pigeon/messages.dart` after editing.
@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'super_app_dpop',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut: 'android/src/main/kotlin/iq/gov/gudea/super_app_dpop/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'iq.gov.gudea.super_app_dpop'),
    swiftOut: ['ios/super_app_dpop/Sources/super_app_dpop/Messages.g.swift'],
  ),
)
/// The public half of a P-256 key, as the base64url `x` and `y` of a JWK.
class DeviceKeyInfo {
  DeviceKeyInfo({
    required this.x,
    required this.y,
    required this.hardwareBacked,
    required this.securityLevel,
  });

  String x;
  String y;

  /// True when the private key lives in the Secure Enclave (iOS) or in
  /// TEE / StrongBox hardware (Android).
  bool hardwareBacked;

  /// `secure_enclave`, `strongbox`, `tee` or `software`.
  String securityLevel;
}

/// A non-exportable ES256 signing key kept by the OS. The private key never
/// reaches Dart: Dart asks the OS to sign bytes with it.
@HostApi()
abstract class DeviceKeyApi {
  /// The key stored under [alias], or null when there is none.
  @async
  DeviceKeyInfo? getKey(String alias);

  /// Creates a new key under [alias], replacing any old one. Fails with
  /// code `no_hardware` when no secure hardware is available.
  @async
  DeviceKeyInfo createKey(String alias);

  /// ECDSA P-256 SHA-256 signature of [data] as raw `r || s` (64 bytes),
  /// the form a JWS ES256 signature takes. Fails with `key_not_found`.
  @async
  Uint8List sign(String alias, Uint8List data);

  @async
  void deleteKey(String alias);
}
