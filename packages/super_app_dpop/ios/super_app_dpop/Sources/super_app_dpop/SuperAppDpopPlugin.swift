import Flutter
import Foundation
import Security

/// Keeps an ES256 key in the Secure Enclave. The private key is created
/// inside the Enclave and can never leave it: the app can only ask the
/// Enclave to sign with it. The key stays on this device (no backup, no
/// iCloud Keychain), so a restore to a new phone needs a new sign-in.
public class SuperAppDpopPlugin: NSObject, FlutterPlugin, DeviceKeyApi {
  public static func register(with registrar: FlutterPluginRegistrar) {
    DeviceKeyApiSetup.setUp(binaryMessenger: registrar.messenger(), api: SuperAppDpopPlugin())
  }

  private func tag(_ alias: String) -> Data { Data("iq.gov.gudea.dpop.\(alias)".utf8) }

  private func findKey(_ alias: String) -> SecKey? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrApplicationTag as String: tag(alias),
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecReturnRef as String: true,
    ]
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let item else {
      return nil
    }
    return (item as! SecKey)
  }

  private func info(_ key: SecKey) throws -> DeviceKeyInfo {
    guard let pub = SecKeyCopyPublicKey(key),
      let raw = SecKeyCopyExternalRepresentation(pub, nil) as Data?,
      raw.count == 65, raw.first == 0x04
    else {
      throw PigeonError(code: "bad_key", message: "Unreadable public key", details: nil)
    }
    return DeviceKeyInfo(
      x: b64(raw.subdata(in: 1..<33)),
      y: b64(raw.subdata(in: 33..<65)),
      hardwareBacked: true,
      securityLevel: "secure_enclave"
    )
  }

  func getKey(alias: String) async throws -> DeviceKeyInfo? {
    guard let key = findKey(alias) else { return nil }
    return try info(key)
  }

  func createKey(alias: String) async throws -> DeviceKeyInfo {
    #if targetEnvironment(simulator)
      throw PigeonError(code: "no_hardware", message: "No Secure Enclave on the simulator", details: nil)
    #else
      try await deleteKey(alias: alias)
      var error: Unmanaged<CFError>?
      guard
        let access = SecAccessControlCreateWithFlags(
          nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, &error)
      else {
        throw PigeonError(code: "create_failed", message: "\(error!.takeRetainedValue())", details: nil)
      }
      let attributes: [String: Any] = [
        kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
        kSecAttrKeySizeInBits as String: 256,
        kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
        kSecPrivateKeyAttrs as String: [
          kSecAttrIsPermanent as String: true,
          kSecAttrApplicationTag as String: tag(alias),
          kSecAttrAccessControl as String: access,
        ],
      ]
      guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
        let message = error.map { "\($0.takeRetainedValue())" } ?? "unknown"
        throw PigeonError(code: "no_hardware", message: message, details: nil)
      }
      return try info(key)
    #endif
  }

  func sign(alias: String, data: FlutterStandardTypedData) async throws -> FlutterStandardTypedData {
    guard let key = findKey(alias) else {
      throw PigeonError(code: "key_not_found", message: "No device key '\(alias)'", details: nil)
    }
    var error: Unmanaged<CFError>?
    guard
      let der = SecKeyCreateSignature(
        key, .ecdsaSignatureMessageX962SHA256, data.data as CFData, &error) as Data?
    else {
      let message = error.map { "\($0.takeRetainedValue())" } ?? "unknown"
      throw PigeonError(code: "sign_failed", message: message, details: nil)
    }
    return FlutterStandardTypedData(bytes: try SuperAppDpopPlugin.derToRaw(der))
  }

  func deleteKey(alias: String) async throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrApplicationTag as String: tag(alias),
    ]
    SecItemDelete(query as CFDictionary)
  }

  private func b64(_ d: Data) -> String {
    d.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  /// DER `SEQUENCE { INTEGER r, INTEGER s }` to raw `r || s`, 32 bytes each.
  static func derToRaw(_ der: Data) throws -> Data {
    let b = [UInt8](der)
    var i = 2
    if b.count > 1, b[1] & 0x80 != 0 { i += Int(b[1] & 0x7f) }
    func readInt() throws -> Data {
      guard i + 1 < b.count, b[i] == 0x02 else {
        throw PigeonError(code: "sign_failed", message: "Bad ECDSA signature", details: nil)
      }
      let len = Int(b[i + 1])
      guard i + 2 + len <= b.count else {
        throw PigeonError(code: "sign_failed", message: "Bad ECDSA signature", details: nil)
      }
      var v = Array(b[(i + 2)..<(i + 2 + len)])
      i += 2 + len
      while v.count > 32, v.first == 0 { v.removeFirst() }
      return Data(repeating: 0, count: 32 - v.count) + Data(v)
    }
    return try readInt() + readInt()
  }
}
