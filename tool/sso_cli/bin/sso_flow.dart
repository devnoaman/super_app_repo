/// Runs the whole mini app code request against the real Gudea backend, the
/// way the super app will: one DPoP key, a login, consent, then the code.
/// TEST TOOL: the key is a plain file on disk.
///
///   1. Load or make the DPoP key (dpop_key.json). DPoP ties the login token
///      to this key: every later call must carry a fresh proof (a small
///      signed note, a JWT) made with the same key.
///   2. POST the login with a proof, and read the access token from the reply.
///   3. POST consent (skip with --skip-consent) with the token and a new proof.
///   4. Make a fresh PKCE pair and nonce, then POST the code request.
///      PKCE: a random secret (verifier) stays here, only its SHA-256
///      (challenge) is sent; whoever redeems the code must show the verifier.
///   5. Print every request and reply, with secrets shortened.
///
/// Run from the tool/sso_cli folder. Keep the password out of your shell
/// history by putting the login body in an environment variable or a file:
///
///   export GUDEA_LOGIN_BODY='{"phone":"...","password":"..."}'
///   dart run bin/sso_flow.dart
///
/// Options (environment variable in brackets, then the default):
///   --login-url <url>        [GUDEA_LOGIN_URL]  https://uat.gudea.gov.iq/api/v1/auth/login
///   --login-body <json>      [GUDEA_LOGIN_BODY] the login request's JSON body
///   --login-body-file <path> read the login body from a file instead
///   --api <base url>         [GUDEA_API]        https://gudea-admin.test/api/v1
///                            consent = <api>/oauth/mini-app/consent,
///                            code    = <api>/oauth/mini-app/code
///   --token-field <a.b.c>    where the access token is in the login reply
///                            (default: tries user.token (the UAT shape),
///                            access_token, token, data.access_token,
///                            data.token, accessToken, data.accessToken)
///   --client-id <id>         [GUDEA_CLIENT_ID]  1
///   --scope "<scopes>"       openid profile phone
///   --origin <origin>        [GUDEA_ORIGIN]     https://events.gudea.example
///   --skip-consent           do not call the consent endpoint
///   --key <file>             dpop_key.json
///   --insecure               accept self-signed HTTPS certificates (local
///                            hosts like gudea-admin.test only)
///   --show-secrets           print tokens and the code in full
///
/// Against the local Node.js test server (tool/test_backends/gudea_auth_server, `npm start`):
///
///   export GUDEA_LOGIN_BODY='{"phone":"07700000000","password":"demo-password"}'
///   dart run bin/sso_flow.dart --login-url http://localhost:8081/api/v1/auth/login \
///     --api http://localhost:8081/api/v1 --client-id dev-mini-app \
///     --origin http://localhost:55414
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:jose/jose.dart';

late final bool _showSecrets;

Future<void> main(List<String> argv) async {
  final args = _Args(argv);
  _showSecrets = args.flag('--show-secrets');
  final loginUrl = args.value(
    '--login-url',
    env: 'GUDEA_LOGIN_URL',
    fallback: 'https://uat.gudea.gov.iq/api/v1/auth/login',
  )!;
  final api = args
      .value('--api', env: 'GUDEA_API', fallback: 'https://gudea-admin.test/api/v1')!
      .replaceAll(RegExp(r'/+$'), '');
  final bodyFile = args.value('--login-body-file');
  final loginBodyText = bodyFile != null
      ? File(bodyFile).readAsStringSync()
      : args.value('--login-body', env: 'GUDEA_LOGIN_BODY');
  final tokenField = args.value('--token-field');
  final clientId = args.value('--client-id', env: 'GUDEA_CLIENT_ID', fallback: '1')!;
  final scope = args.value('--scope', fallback: 'openid profile phone')!;
  final origin = args.value(
    '--origin',
    env: 'GUDEA_ORIGIN',
    fallback: 'https://events.gudea.example',
  )!;
  final skipConsent = args.flag('--skip-consent');
  final keyPath = args.value('--key', fallback: 'dpop_key.json')!;
  final insecure = args.flag('--insecure');
  args.done();

  if (loginBodyText == null) {
    _fail(
      'No login body. Set GUDEA_LOGIN_BODY, or pass --login-body-file <path>.\n'
      'Example: export GUDEA_LOGIN_BODY=\'{"phone":"...","password":"..."}\'',
    );
  }
  final Object? loginBody;
  try {
    loginBody = jsonDecode(loginBodyText);
  } on FormatException catch (e) {
    _fail('The login body is not valid JSON: ${e.message}');
  }

  final http = HttpClient();
  if (insecure) {
    http.badCertificateCallback = (_, host, _) {
      stderr.writeln('!! Accepting an untrusted certificate for $host (--insecure)');
      return true;
    };
  }
  final key = _loadOrCreateKey(keyPath);
  final dpop = _Dpop(key);
  _title('DPoP key');
  print('file: $keyPath');
  print('thumbprint (jkt, the id the server saves for this key): ${dpop.jkt}');

  try {
    // ── 1. Login ──────────────────────────────────────────────────────
    _title('1. Login');
    final login = await _send(http, dpop, 'POST', loginUrl, loginBody);
    if (login.status != 200 && login.status != 201) _stop('Login failed.');
    final loginJson = login.json;
    final token = tokenField != null
        ? _pick(loginJson, tokenField)
        : _firstOf(loginJson, const [
            'user.token',
            'access_token',
            'token',
            'data.access_token',
            'data.token',
            'accessToken',
            'data.accessToken',
          ]);
    if (token is! String || token.isEmpty) {
      _stop(
        'Could not find the access token in the login reply. '
        'Pass --token-field with its path, e.g. --token-field data.access_token',
      );
    }
    final tokenType =
        _firstOf(loginJson, const ['token_type', 'data.token_type']) ?? '(none)';
    final dpopBound =
        _firstOf(loginJson, const ['dpop_bound', 'data.dpop_bound']) == true;
    print(
      'access token: ${_mask(token)}   token_type: $tokenType   '
      'dpop_bound: $dpopBound',
    );
    // Rollout phase 1: token_type stays "bearer" and `dpop_bound: true` says
    // the key was recorded. Phase 3 changes token_type to "DPoP".
    if (!dpopBound && '$tokenType'.toLowerCase() != 'dpop') {
      print(
        '!! WARNING: the reply has no "dpop_bound": true (and token_type is not '
        '"DPoP"). The server may not have recorded the key, so the consent and '
        'code calls should fail with 401.',
      );
    }

    // ── 2. Consent ────────────────────────────────────────────────────
    if (skipConsent) {
      _title('2. Consent: skipped (--skip-consent)');
    } else {
      _title('2. Consent');
      final consent = await _send(
        http,
        dpop,
        'POST',
        '$api/oauth/mini-app/consent',
        {'client_id': clientId, 'scope': scope},
        accessToken: token,
      );
      if (consent.status ~/ 100 != 2) _stop('Consent failed.');
    }

    // ── 3. Code ───────────────────────────────────────────────────────
    _title('3. Code request');
    final verifier = _random(32);
    final challenge = _s256(verifier);
    final nonce = _random(16);
    print('new PKCE verifier (kept here, never sent): ${_mask(verifier)}');
    print('its challenge = BASE64URL(SHA-256(verifier)): $challenge');
    print('new nonce: $nonce');
    final code = await _send(
      http,
      dpop,
      'POST',
      '$api/oauth/mini-app/code',
      {
        'client_id': clientId,
        'scope': scope,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'nonce': nonce,
        'origin': origin,
      },
      accessToken: token,
    );
    if (code.status != 200) _stop('Code request failed.');

    _title('Done: for the redeem call (step 10) you need these');
    final c = _pick(code.json, 'code') ?? _pick(code.json, 'data.code');
    print('code=${c ?? '(not found in reply)'}');
    print('expires_in: ${_pick(code.json, 'expires_in') ?? _pick(code.json, 'data.expires_in')}');
    print('code_verifier=$verifier');
    print('nonce=$nonce');
  } on _Stop catch (s) {
    stderr.writeln('\n✗ ${s.message}');
    exitCode = 1;
  } on SocketException catch (e) {
    stderr.writeln('\n✗ Could not reach the server: ${e.message} (${e.address?.host ?? ''})');
    exitCode = 1;
  } on HandshakeException catch (e) {
    stderr.writeln(
      '\n✗ HTTPS certificate not trusted: ${e.message}\n'
      '  For a local host like gudea-admin.test, add --insecure.',
    );
    exitCode = 1;
  } on HttpException catch (e) {
    stderr.writeln('\n✗ HTTP error: ${e.message}');
    exitCode = 1;
  } on TimeoutException {
    stderr.writeln('\n✗ The server did not answer within 20 seconds.');
    exitCode = 1;
  } finally {
    http.close(force: true);
  }
}

// ─── HTTP ───────────────────────────────────────────────────────────────

class _Reply {
  _Reply(this.status, this.text, this.headers);
  final int status;
  final String text;
  final HttpHeaders headers;
  Object? get json {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }
}

/// Sends one JSON request with a fresh DPoP proof. If the server asks for a
/// server nonce (RFC 9449 section 8: `DPoP-Nonce` header + `use_dpop_nonce`),
/// retries once with it.
Future<_Reply> _send(
  HttpClient http,
  _Dpop dpop,
  String method,
  String url,
  Object? body, {
  String? accessToken,
}) async {
  final uri = Uri.parse(url);
  String? serverNonce;
  for (var attempt = 0; ; attempt++) {
    final proof = dpop.proof(method, uri, accessToken: accessToken, nonce: serverNonce);
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'DPoP': proof,
      if (accessToken != null) 'Authorization': 'DPoP $accessToken',
    };
    print('→ $method $url');
    headers.forEach((k, v) {
      final shown = switch (k) {
        'Authorization' => 'DPoP ${_mask(accessToken!)}',
        'DPoP' => '${_mask(v)}  (fresh proof, claims: ${jsonEncode(_claims(v))})',
        _ => v,
      };
      print('  $k: $shown');
    });
    print('  body: ${_pretty(_redact(body))}');

    final req = await http.openUrl(method, uri);
    headers.forEach(req.headers.set);
    req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close().timeout(const Duration(seconds: 20));
    final text = await res.transform(utf8.decoder).join();
    final reply = _Reply(res.statusCode, text, res.headers);

    print('← ${res.statusCode} ${res.reasonPhrase}');
    for (final h in ['content-type', 'www-authenticate', 'dpop-nonce', 'retry-after', 'cache-control']) {
      final v = res.headers.value(h);
      if (v != null) print('  $h: $v');
    }
    final json = reply.json;
    print('  body: ${json != null ? _pretty(_redact(json)) : (text.isEmpty ? '(empty)' : text)}');

    final newNonce = res.headers.value('dpop-nonce');
    final wantsNonce = (res.statusCode == 400 || res.statusCode == 401) &&
        newNonce != null &&
        '${(json is Map ? json['error'] : '')}${res.headers.value('www-authenticate') ?? ''}'
            .contains('use_dpop_nonce');
    if (wantsNonce && attempt == 0) {
      print('  (server asked for its DPoP nonce: retrying once with it)\n');
      serverNonce = newNonce;
      continue;
    }
    return reply;
  }
}

// ─── DPoP (RFC 9449) ────────────────────────────────────────────────────

class _Dpop {
  _Dpop(this.key)
      : public = {
          'kty': key.toJson()['kty'],
          'crv': key.toJson()['crv'],
          'x': key.toJson()['x'],
          'y': key.toJson()['y'],
        };
  final JsonWebKey key;
  final Map<String, dynamic> public;

  /// RFC 7638 thumbprint.
  String get jkt => _b64(sha256
      .convert(utf8.encode(jsonEncode(
          {'crv': public['crv'], 'kty': 'EC', 'x': public['x'], 'y': public['y']})))
      .bytes);

  String proof(String method, Uri uri, {String? accessToken, String? nonce}) {
    final builder = JsonWebSignatureBuilder()
      ..jsonContent = {
        'htm': method,
        // The URL without query or fragment (RFC 9449 section 4.2).
        'htu': '${uri.scheme}://${uri.authority}${uri.path}',
        'iat': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'jti': _random(16),
        if (accessToken != null) 'ath': _s256(accessToken),
        if (nonce != null) 'nonce': nonce,
      }
      ..setProtectedHeader('typ', 'dpop+jwt')
      ..setProtectedHeader('jwk', public)
      ..addRecipient(key, algorithm: 'ES256');
    return builder.build().toCompactSerialization();
  }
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
  print('Made a new DPoP key in $path (a private key: keep it out of git).');
  return key;
}

Map<String, dynamic> _claims(String jwt) {
  final part = jwt.split('.')[1];
  return jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(part))))
      as Map<String, dynamic>;
}

// ─── Small helpers ──────────────────────────────────────────────────────

final _secretKey = RegExp(
  r'pass|secret|pin|otp|token|^code$|verifier|assertion',
  caseSensitive: false,
);

/// Copies [v] with secret-looking values shortened (unless --show-secrets).
Object? _redact(Object? v, [String? name]) {
  if (v is Map) {
    return {for (final e in v.entries) e.key: _redact(e.value, '${e.key}')};
  }
  if (v is List) return [for (final x in v) _redact(x, name)];
  if (v is String && name != null && _secretKey.hasMatch(name)) {
    return RegExp(r'pass|secret|pin|otp', caseSensitive: false).hasMatch(name)
        ? '•••'
        : _mask(v);
  }
  return v;
}

String _mask(String s) =>
    _showSecrets || s.length <= 12 ? s : '${s.substring(0, 8)}…(${s.length} chars)';

String _pretty(Object? v) =>
    const JsonEncoder.withIndent('  ').convert(v).replaceAll('\n', '\n  ');

Object? _pick(Object? json, String path) {
  Object? cur = json;
  for (final part in path.split('.')) {
    if (cur is! Map) return null;
    cur = cur[part];
  }
  return cur;
}

Object? _firstOf(Object? json, List<String> paths) {
  for (final p in paths) {
    final v = _pick(json, p);
    if (v != null) return v;
  }
  return null;
}

String _s256(String input) => _b64(sha256.convert(utf8.encode(input)).bytes);

String _random(int bytes) {
  final r = Random.secure();
  return _b64([for (var i = 0; i < bytes; i++) r.nextInt(256)]);
}

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

void _title(String t) => print('\n━━ $t ━━');

class _Stop implements Exception {
  _Stop(this.message);
  final String message;
}

Never _stop(String message) => throw _Stop(message);

Never _fail(String message) {
  stderr.writeln(message);
  exit(64);
}

class _Args {
  _Args(List<String> argv) : _rest = [...argv];
  final List<String> _rest;

  bool flag(String name) => _rest.remove(name);

  String? value(String name, {String? env, String? fallback}) {
    final i = _rest.indexOf(name);
    if (i >= 0) {
      if (i + 1 >= _rest.length) _fail('$name needs a value');
      final v = _rest[i + 1];
      _rest.removeRange(i, i + 2);
      return v;
    }
    final e = env == null ? null : Platform.environment[env];
    return (e != null && e.isNotEmpty) ? e : fallback;
  }

  void done() {
    if (_rest.isNotEmpty) _fail('Unknown option: ${_rest.first}\nSee the top of bin/sso_flow.dart for options.');
  }
}
