// GudeaAuthProvider against the Node test Gudea server
// (tool/test_backends/gudea_auth_server), over real HTTP. Needs Node 20+.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_dpop/super_app_dpop.dart';
import 'package:http/http.dart' as http;
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_mobile/features/auth/gudea_auth_provider.dart';

const _origin = 'https://events.example.com';
const _clientId = 'events';
const _phone = '07700000000';
const _password = 'demo-password';
final _serverDir = Directory('../../tool/test_backends/gudea_auth_server');

final _app = MiniAppEntity(
  id: _clientId,
  name: 'Events',
  url: '$_origin/app/',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const [],
  apiKey: 'key',
  primaryColor: Colors.teal,
);

final _grant = MiniAppAuthGrant(
  miniApp: _app,
  userId: 'u1',
  scopes: const ['profile'],
  codeChallenge: 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
  nonce: 'nonce-0123456789abcdef',
);

/// Breaks the DPoP proof of the first [count] requests.
class _BreakProofs extends http.BaseClient {
  _BreakProofs(this.count);
  int count;
  final _inner = http.Client();
  final proofs = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final proof = request.headers['dpop'];
    if (proof != null) proofs.add(proof);
    if (proof != null && count > 0) {
      count--;
      request.headers['dpop'] = '${proof.substring(0, proof.length - 4)}AAAA';
    }
    return _inner.send(request);
  }
}

class _Source implements GudeaSessionSource {
  _Source(this.token, {this.renewed});
  String? token;
  String? renewed;
  final renewCalls = <String>[];
  @override
  Future<String?> accessToken(String userId) async => token;
  @override
  Future<String?> renew(String userId, String stale) async {
    renewCalls.add(stale);
    return renewed;
  }
}

class _LostKey implements DpopKey {
  final _real = SoftwareDpopKey();
  @override
  Map<String, String> get publicJwk => _real.publicJwk;
  @override
  Future<Uint8List> sign(Uint8List input) async =>
      throw const DeviceKeyException(DeviceKeyErrorCode.keyLost, 'gone');
}

Future<int> _freePort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = s.port;
  await s.close();
  return port;
}

void main() {
  late Process server;
  late String issuer;

  setUpAll(() async {
    if (!Directory('${_serverDir.path}/node_modules').existsSync()) {
      final r = await Process.run('npm', [
        'install',
        '--silent',
      ], workingDirectory: _serverDir.path);
      if (r.exitCode != 0) fail('npm install failed: ${r.stderr}');
    }
  });

  setUp(() async {
    final port = await _freePort();
    issuer = 'http://localhost:$port';
    server = await Process.start('node', [
      'bin/serve.js',
      '--port',
      '$port',
      '--client-id',
      _clientId,
      '--mini-app-origin',
      _origin,
    ], workingDirectory: _serverDir.path, environment: {'QUIET': '1'});
    await server.stdout
        .transform(utf8.decoder)
        .firstWhere((l) => l.contains('listening on'))
        .timeout(const Duration(seconds: 15));
  });

  tearDown(() => server.kill());

  String api() => '$issuer/api/v1';

  GudeaPasswordLogin passwordLogin(DpopKey key) => GudeaPasswordLogin(
    apiBase: api(),
    phone: _phone,
    password: _password,
    key: key,
  );

  /// What an app without DPoP does: a plain login, an unbound token.
  Future<String> oldLogin() async {
    final res = await http.post(
      Uri.parse('${api()}/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'phone': _phone, 'password': _password}),
    );
    return ((jsonDecode(res.body) as Map)['user'] as Map)['token'] as String;
  }

  test('dev password login bound to the key: gets a code', () async {
    final key = SoftwareDpopKey();
    final p = GudeaAuthProvider(
      issuer: issuer,
      dpopKey: key,
      sessionSource: passwordLogin(key),
    );
    expect((await p.authorize(_grant)).code, isNotEmpty);
  });

  test('token exchange (Flow B) gives a token for the mini app', () async {
    final key = SoftwareDpopKey();
    final p = GudeaAuthProvider(
      issuer: issuer,
      dpopKey: key,
      sessionSource: passwordLogin(key),
    );
    final t = await p.accessToken(_grant);
    expect(t.token, isNotEmpty);
  });

  test('a token bound to another key is refused: sign in', () async {
    String? signIn;
    final p = GudeaAuthProvider(
      issuer: issuer,
      dpopKey: SoftwareDpopKey(),
      sessionSource: passwordLogin(SoftwareDpopKey()),
      onSignInNeeded: (u) => signIn = u,
    );
    await expectLater(p.authorize(_grant), throwsA(isA<ShellException>()));
    expect(signIn, 'u1');
  });

  test('a token from an old login is bound once, then works', () async {
    final key = SoftwareDpopKey();
    final p = GudeaAuthProvider(
      issuer: issuer,
      dpopKey: key,
      sessionSource: _Source(await oldLogin()),
    );
    expect((await p.authorize(_grant)).code, isNotEmpty);
  });

  test('a refused proof is retried once with a fresh one', () async {
    final key = SoftwareDpopKey();
    final client = _BreakProofs(1);
    final p = GudeaAuthProvider(
      issuer: issuer,
      dpopKey: key,
      client: client,
      sessionSource: passwordLogin(key),
    );
    expect((await p.authorize(_grant)).code, isNotEmpty);
    // consent (broken), consent again, code
    expect(client.proofs, hasLength(3));
    expect(client.proofs.toSet(), hasLength(3));
  });

  test('a lost device key asks for sign-in', () async {
    String? signIn;
    final p = GudeaAuthProvider(
      issuer: issuer,
      dpopKey: _LostKey(),
      sessionSource: _Source('t'),
      onSignInNeeded: (u) => signIn = u,
    );
    await expectLater(
      p.authorize(_grant),
      throwsA(
        isA<ShellException>().having(
          (e) => e.code,
          'code',
          ShellErrorCode.unauthenticated,
        ),
      ),
    );
    expect(signIn, 'u1');
  });

  test('an unknown token is renewed through the session source', () async {
    final key = SoftwareDpopKey();
    final fresh = await passwordLogin(key).accessToken('u1');
    final source = _Source('unknown-token', renewed: fresh);
    final p = GudeaAuthProvider(
      issuer: issuer,
      dpopKey: key,
      sessionSource: source,
    );
    expect((await p.authorize(_grant)).code, isNotEmpty);
    expect(source.renewCalls, ['unknown-token']);
  });

  test('signed out: no token asks for sign-in', () async {
    String? signIn;
    final p = GudeaAuthProvider(
      issuer: issuer,
      sessionSource: _Source(null),
      onSignInNeeded: (u) => signIn = u,
    );
    await expectLater(p.authorize(_grant), throwsA(isA<ShellException>()));
    expect(signIn, 'u1');
  });
}
