# super_app_dpop

DPoP (RFC 9449) proofs signed by a device key the app can use but never read:
the Secure Enclave on iOS, the Android Keystore (StrongBox, else TEE) on Android.
A token bound to this key is useless when copied off the phone.

## Use with api_client (the Gudea app)

```dart
// Right before login: a new key, so the new session is bound to it.
final key = await DeviceDpopKey.create();
final proofs = DpopProofs(key);
Configuration.dpop = DpopConfig(
  // Phase 1: only login / sign-up / refresh carry a proof; every other
  // endpoint keeps `Authorization: Bearer`.
  proof: (r) => proofs.proof(r.method, r.uri,
      accessToken: r.accessToken, nonce: r.nonce),
);
```

At later app starts, `DeviceDpopKey.load()` returns the same key. `null` means
the key is gone (reinstall, restored phone): the bound session cannot be used,
so ask the user to sign in again. On sign-out, call `key.delete()`.

Leave `Configuration.dpop` null and api_client behaves exactly as before.

## Errors

`DeviceKeyException.code`:
- `noHardware`: no Secure Enclave / Keystore hardware (e.g. the iOS simulator).
  Use `SoftwareDpopKey` only in tests and debug builds.
- `keyLost`: the key was deleted; sign in again.

## Try it on a phone

Run `example/` and tap the key button: it shows the security level
(`secure_enclave`, `strongbox` or `tee`), the key thumbprint and a proof.
