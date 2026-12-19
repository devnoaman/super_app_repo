import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'dpop_key.dart';

/// Builds DPoP proofs (RFC 9449): a short JWT, signed by [key], that names
/// one request (method and URL), the time, a one-off id, and the hash of the
/// access token when one is sent. A stolen token is useless without the key.
///
/// Make a fresh proof for every request, retries included: the server
/// refuses a proof it has seen before.
class DpopProofs {
  DpopProofs(this.key, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DpopKey key;
  final DateTime Function() _clock;

  /// Server nonces (`DPoP-Nonce` response header), per origin.
  final _nonces = <String, String>{};

  /// The `DPoP` header value for [method] on [uri]. Pass [accessToken] when
  /// the request carries `Authorization: DPoP <token>`. [nonce] overrides
  /// the one kept by [rememberNonce] (api_client tracks nonces itself).
  Future<String> proof(
    String method,
    Uri uri, {
    String? accessToken,
    String? nonce,
  }) async {
    final header = {'typ': 'dpop+jwt', 'alg': 'ES256', 'jwk': key.publicJwk};
    nonce ??= _nonces[_origin(uri)];
    final payload = {
      'jti': _randomId(),
      'htm': method.toUpperCase(),
      'htu': htu(uri),
      'iat': _clock().millisecondsSinceEpoch ~/ 1000,
      if (accessToken != null)
        'ath': _b64(sha256.convert(ascii.encode(accessToken)).bytes),
      'nonce': ?nonce,
    };
    final input = '${_b64json(header)}.${_b64json(payload)}';
    final sig = await key.sign(Uint8List.fromList(ascii.encode(input)));
    return '$input.${_b64(sig)}';
  }

  /// Keeps the server's `DPoP-Nonce` from a response, if it sent one, for
  /// the next proofs to that origin. Returns true when it was new.
  bool rememberNonce(Uri uri, String? nonce) {
    if (nonce == null || nonce.isEmpty) return false;
    return _nonces[_origin(uri)] != (_nonces[_origin(uri)] = nonce);
  }

  /// True when a response says the proof itself was refused (stale clock,
  /// replay, or a nonce is needed), so the request is worth one retry with a
  /// fresh proof. Covers both a resource server (401 + `WWW-Authenticate`)
  /// and an authorization server (400 + JSON `error`).
  static bool isProofRejected(
    int status, {
    String? wwwAuthenticate,
    String? error,
  }) {
    const codes = {'invalid_dpop_proof', 'use_dpop_nonce'};
    if (error != null && codes.contains(error)) return true;
    final w = wwwAuthenticate ?? '';
    return status == 401 && codes.any((c) => w.contains('error="$c"'));
  }

  /// The `htu` claim: scheme, host, port and path, without query or fragment.
  static String htu(Uri uri) =>
      Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: uri.path,
      ).toString();

  static String _origin(Uri u) => '${u.scheme}://${u.host}:${u.port}';

  static final _random = Random.secure();
  static String _randomId() =>
      _b64(List<int>.generate(16, (_) => _random.nextInt(256)));
  static String _b64json(Object o) => _b64(utf8.encode(jsonEncode(o)));
  static String _b64(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');
}
