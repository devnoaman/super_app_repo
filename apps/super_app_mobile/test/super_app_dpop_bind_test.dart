// The silent bind of a Bearer-only session, against a scripted Gudea.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_mobile/features/auth/gudea_auth_provider.dart';

final _grant = MiniAppAuthGrant(
  miniApp: MiniAppEntity(
    id: 'events',
    name: 'Events',
    url: 'https://events.example.com/app/',
    version: '1.0.0',
    requiredVersion: '1.0.0',
    requiredPermissions: const [],
    apiKey: 'key',
    primaryColor: Colors.teal,
  ),
  userId: 'u1',
  scopes: const ['profile'],
  codeChallenge: 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
  nonce: 'nonce-0123456789abcdef',
);

class _Source implements GudeaSessionSource {
  int renewCalls = 0;
  @override
  Future<String?> accessToken(String userId) async => 'bearer-only';
  @override
  Future<String?> renew(String userId, String stale) async {
    renewCalls++;
    return null;
  }
}

final _unbound = http.Response(
  jsonEncode({
    'error': 'invalid_token',
    'error_description': 'token not bound to a key',
    'dpop_bind_required': true,
  }),
  401,
  headers: {'www-authenticate': 'DPoP error="invalid_token"'},
);
http.Response _plainInvalid() => http.Response(
  jsonEncode({'error': 'invalid_token'}),
  401,
  headers: {'www-authenticate': 'DPoP error="invalid_token"'},
);
http.Response _ok(String path) => path.endsWith('/consent')
    ? http.Response('', 204)
    : http.Response(jsonEncode({'code': 'c1', 'expires_in': 60}), 200);

void main() {
  test('unbound: binds once, retries once, succeeds', () async {
    final binds = <String>[];
    final client = MockClient((r) async {
      final token = r.headers['authorization'];
      return token == 'DPoP bound' ? _ok(r.url.path) : _unbound;
    });
    final p = GudeaAuthProvider(
      issuer: 'https://gudea.test',
      client: client,
      sessionSource: _Source(),
      upgradeSession: (u, t) async {
        binds.add(t);
        return 'bound';
      },
    );
    expect((await p.authorize(_grant)).code, 'c1');
    expect(binds, ['bearer-only']);
  });

  test('still unbound after the bind: sign in, no loop', () async {
    var binds = 0, calls = 0;
    String? signIn;
    final p = GudeaAuthProvider(
      issuer: 'https://gudea.test',
      client: MockClient((_) async {
        calls++;
        return _unbound;
      }),
      sessionSource: _Source(),
      onSignInNeeded: (u) => signIn = u,
      upgradeSession: (_, _) async {
        binds++;
        return 'still-bad';
      },
    );
    await expectLater(p.authorize(_grant), throwsA(isA<ShellException>()));
    expect(binds, 1);
    expect(calls, 2);
    expect(signIn, 'u1');
  });

  test('a failed bind: sign in', () async {
    String? signIn;
    final p = GudeaAuthProvider(
      issuer: 'https://gudea.test',
      client: MockClient((_) async => _unbound),
      sessionSource: _Source(),
      onSignInNeeded: (u) => signIn = u,
      upgradeSession: (_, _) async => throw Exception('bind 500'),
    );
    await expectLater(p.authorize(_grant), throwsA(isA<ShellException>()));
    expect(signIn, 'u1');
  });

  test('plain invalid_token never binds: renew, then sign in', () async {
    var binds = 0;
    String? signIn;
    final source = _Source();
    final p = GudeaAuthProvider(
      issuer: 'https://gudea.test',
      client: MockClient((_) async => _plainInvalid()),
      sessionSource: source,
      onSignInNeeded: (u) => signIn = u,
      upgradeSession: (_, _) async {
        binds++;
        return 'bound';
      },
    );
    await expectLater(p.authorize(_grant), throwsA(isA<ShellException>()));
    expect(binds, 0);
    expect(source.renewCalls, 1);
    expect(signIn, 'u1');
  });
}
