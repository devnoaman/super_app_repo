/// Makes DPoP proofs (RFC 9449) by hand, for testing the Gudea endpoints in
/// Postman or curl. Not for production: the key is a plain file on disk.
///
/// A DPoP proof is a small signed note (a JWT) that says "this request, to
/// this URL, right now, comes from the holder of this key". The server ties
/// the login token to the key, so later requests must carry a proof signed
/// by the same key.
///
/// Usage (from the tool/sso_cli folder):
///
///   dart run bin/dpop_proof.dart key
///       Makes dpop_key.json (the private key) if it does not exist yet and
///       prints its thumbprint (jkt), the id the server stores for the key.
///
///   dart run bin/dpop_proof.dart proof POST https://uat.gudea.gov.iq/api/v1/auth/login
///       A proof for the login request (no token yet).
///
///   dart run bin/dpop_proof.dart proof POST https://gudea-admin.test/api/v1/oauth/mini-app/code --token <access token>
///       A proof for a request that sends `Authorization: DPoP <token>`.
///       --token adds `ath`, the SHA-256 of the token.
///
/// Options: --key <file> uses another key file (default dpop_key.json).
///
/// The proof is printed alone on stdout, so on a Mac you can append
/// `| pbcopy` and paste it into Postman's `DPoP` header. Each proof works
/// once and for about 60 seconds: make a new one for every send.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:jose/jose.dart';

const _usage = '''
Usage:
  dart run bin/dpop_proof.dart key [--key <file>]
  dart run bin/dpop_proof.dart proof <METHOD> <URL> [--token <access token>] [--key <file>]
''';

void main(List<String> args) {
  final rest = [...args];
  final keyPath = _option(rest, '--key') ?? 'dpop_key.json';
  final token = _option(rest, '--token');

  if (rest.isEmpty) _fail(_usage);
  switch (rest.first) {
    case 'key':
      final key = _loadOrCreateKey(keyPath);
      stdout.writeln(_thumbprint(_publicJwk(key)));
    case 'proof':
      if (rest.length != 3) _fail(_usage);
      final method = rest[1].toUpperCase();
      final url = Uri.tryParse(rest[2]);
      if (url == null || !url.hasScheme || url.host.isEmpty) {
        _fail('Not a full URL: ${rest[2]}');
      }
      final key = _loadOrCreateKey(keyPath);
      // htu is the URL without query or fragment (RFC 9449 section 4.2).
      final htu = '${url.scheme}://${url.authority}${url.path}';
      stdout.writeln(_proof(key, method, htu, token));
      stderr.writeln(
        'htm=$method htu=$htu${token == null ? '' : ' ath=yes'} '
        'jkt=${_thumbprint(_publicJwk(key))}',
      );
    default:
      _fail(_usage);
  }
}

String _proof(JsonWebKey key, String htm, String htu, String? token) {
  final builder = JsonWebSignatureBuilder()
    ..jsonContent = {
      'htm': htm,
      'htu': htu,
      'iat': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'jti': _random(16),
      if (token != null) 'ath': _s256(token),
    }
    ..setProtectedHeader('typ', 'dpop+jwt')
    ..setProtectedHeader('jwk', _publicJwk(key))
    ..addRecipient(key, algorithm: 'ES256');
  return builder.build().toCompactSerialization();
}

JsonWebKey _loadOrCreateKey(String path) {
  final file = File(path);
  if (file.existsSync()) {
    return JsonWebKey.fromJson(
      jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
    );
  }
  final key = JsonWebKey.generate('ES256');
  file.writeAsStringSync(jsonEncode(key.toJson()));
  stderr.writeln('Made a new key in $path. Log in again with this key.');
  return key;
}

Map<String, dynamic> _publicJwk(JsonWebKey key) {
  final jwk = key.toJson();
  return {
    'kty': jwk['kty'],
    'crv': jwk['crv'],
    'x': jwk['x'],
    'y': jwk['y'],
  };
}

/// RFC 7638 thumbprint of a public EC key.
String _thumbprint(Map<String, dynamic> jwk) => _b64(
  sha256.convert(
    utf8.encode(
      jsonEncode({
        'crv': jwk['crv'],
        'kty': 'EC',
        'x': jwk['x'],
        'y': jwk['y'],
      }),
    ),
  ).bytes,
);

String _s256(String input) => _b64(sha256.convert(utf8.encode(input)).bytes);

String _random(int bytes) {
  final r = Random.secure();
  return _b64([for (var i = 0; i < bytes; i++) r.nextInt(256)]);
}

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

String? _option(List<String> args, String name) {
  final i = args.indexOf(name);
  if (i < 0) return null;
  if (i + 1 >= args.length) _fail('$name needs a value');
  final value = args[i + 1];
  args.removeRange(i, i + 2);
  return value;
}

Never _fail(String message) {
  stderr.writeln(message);
  exit(64);
}
