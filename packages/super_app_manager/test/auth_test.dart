import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app({
  List<String> permissions = const ['auth'],
  List<String> scopes = const ['profile', 'phone'],
}) => MiniAppEntity(
  id: 'events',
  name: 'Events',
  url: 'https://events.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: permissions,
  authScopes: scopes,
  primaryColor: Colors.teal,
);

class _Provider implements SuperAppAuthProvider {
  int codes = 0;
  int tokens = 0;
  final grants = <MiniAppAuthGrant>[];

  @override
  Future<AuthCode> authorize(MiniAppAuthGrant grant) async {
    grants.add(grant);
    return AuthCode(
      code: 'code-${++codes}',
      expiresAt: DateTime.now().add(const Duration(minutes: 1)),
      scopes: grant.scopes,
    );
  }

  @override
  Future<AccessToken> accessToken(MiniAppAuthGrant grant) async {
    grants.add(grant);
    return AccessToken(
      token: 'token-${++tokens}',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      scopes: grant.scopes,
    );
  }
}

class _MemoryConsent implements AuthConsentStore {
  final _granted = <String, Set<String>>{};

  @override
  Future<Set<String>> granted(String userId, String miniAppId) async =>
      {...?_granted['$userId/$miniAppId']};

  @override
  Future<void> grant(String userId, String miniAppId, Iterable<String> s) async =>
      (_granted['$userId/$miniAppId'] ??= {}).addAll({'', ...s});

  @override
  Future<void> revoke(String userId, {String? miniAppId}) async =>
      _granted.removeWhere(
        (k, _) => miniAppId == null
            ? k.startsWith('$userId/')
            : k == '$userId/$miniAppId',
      );
}

void main() {
  late _Provider provider;
  late List<AuthConsentDetails> prompts;
  var allow = true;

  setUp(() {
    provider = _Provider();
    prompts = [];
    allow = true;
    SuperAppAuth.provider = provider;
    SuperAppAuth.consent = _MemoryConsent();
    SuperAppAuth.clearTokens();
  });

  tearDown(() => SuperAppAuth.provider = null);

  /// A navigator whose context the handlers use for the consent prompt.
  Future<void> pumpShell(WidgetTester tester) async {
    final key = GlobalKey<NavigatorState>();
    ShellContext.navigatorKey = key;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        builder: (context, child) => SuperAppManagerUiScope(
          ui: SuperAppManagerUi(
            authConsent: (context, details) async {
              prompts.add(details);
              return allow;
            },
          ),
          child: child!,
        ),
        home: const SizedBox(),
      ),
    );
  }

  Future<Res> call<Res>(
    ShellCapability<AuthRequest, Res> capability, {
    List<String> scopes = const [],
    MiniAppEntity? app,
    String user = 'u1',
  }) async {
    final miniApp = app ?? _app();
    final response = await CapabilityRegistry.instance.dispatch(
      jsonDecode(
        jsonEncode(
          ShellEnvelope.request(capability, AuthRequest(scopes: scopes)),
        ),
      ),
      ShellContext(
        miniApp: miniApp,
        currentConfig: () => AppConfig(userId: user, apiEndpoint: ''),
      ),
      grantedPermissions: miniApp.requiredPermissions.toSet(),
    );
    return ShellEnvelope.decodeResponse(
      capability,
      jsonDecode(jsonEncode(response)),
    );
  }

  Matcher throwsCode(String code) => throwsA(
    isA<ShellException>().having((e) => e.code, 'code', code),
  );

  testWidgets('asks once, then signs in silently', (tester) async {
    await pumpShell(tester);

    final first = await call(Capabilities.authorize, scopes: ['profile']);
    expect(first.code, 'code-1');
    expect(prompts.single.scopes, ['profile']);
    expect(provider.grants.single.userId, 'u1');
    expect(provider.grants.single.miniApp.id, 'events');

    await call(Capabilities.authorize, scopes: ['profile']);
    await call(Capabilities.authorize);
    expect(prompts, hasLength(1));

    // A scope the user hasn't seen yet asks again.
    await call(Capabilities.authorize, scopes: ['phone', 'profile']);
    expect(prompts, hasLength(2));
    expect(prompts.last.scopes, ['phone', 'profile']);
  });

  testWidgets('declining is a cancel and is not remembered', (tester) async {
    await pumpShell(tester);
    allow = false;
    await expectLater(
      call(Capabilities.authorize),
      throwsCode(ShellErrorCode.cancelled),
    );
    expect(provider.grants, isEmpty);

    allow = true;
    await call(Capabilities.authorize);
    expect(prompts, hasLength(2));
  });

  testWidgets('consent is per user and can be revoked', (tester) async {
    await pumpShell(tester);
    await call(Capabilities.authorize);
    await call(Capabilities.authorize, user: 'u2');
    expect(prompts, hasLength(2));

    await SuperAppAuth.consent.revoke('u1');
    await call(Capabilities.authorize);
    expect(prompts, hasLength(3));
  });

  testWidgets('offline does not exchange a token', (tester) async {
    await pumpShell(tester);
    SuperAppConnectivity.debugSetOnline(false);
    addTearDown(() => SuperAppConnectivity.debugSetOnline(true));
    await expectLater(
      call(Capabilities.getAccessToken, scopes: ['profile']),
      throwsCode(ShellErrorCode.failed),
    );
    expect(provider.tokens, 0);
  });

  testWidgets('tokens are cached per user until cleared', (tester) async {
    await pumpShell(tester);
    final a = await call(Capabilities.getAccessToken, scopes: ['profile']);
    final b = await call(Capabilities.getAccessToken, scopes: ['profile']);
    expect(b.token, a.token);
    expect(provider.tokens, 1);

    await call(Capabilities.getAccessToken, scopes: ['profile'], user: 'u2');
    expect(provider.tokens, 2);

    SuperAppAuth.clearTokens(userId: 'u1');
    final c = await call(Capabilities.getAccessToken, scopes: ['profile']);
    expect(c.token, isNot(a.token));
    expect(provider.tokens, 3);
  });

  testWidgets('tokens close to expiry are refreshed', (tester) async {
    await pumpShell(tester);
    SuperAppAuth.refreshMargin = const Duration(minutes: 10);
    addTearDown(() => SuperAppAuth.refreshMargin = const Duration(minutes: 1));
    await call(Capabilities.getAccessToken);
    await call(Capabilities.getAccessToken);
    expect(provider.tokens, 2);
  });

  test('scopes outside the catalog are denied', () async {
    await expectLater(
      call(Capabilities.authorize, scopes: ['email']),
      throwsCode(ShellErrorCode.permissionDenied),
    );
  });

  test('needs the auth permission', () async {
    await expectLater(
      call(Capabilities.authorize, app: _app(permissions: const [])),
      throwsCode(ShellErrorCode.permissionDenied),
    );
  });

  test('nobody signed in', () async {
    await expectLater(
      call(Capabilities.getAccessToken, user: ''),
      throwsCode(ShellErrorCode.unauthenticated),
    );
  });

  test('no provider', () async {
    SuperAppAuth.provider = null;
    await expectLater(
      call(Capabilities.authorize),
      throwsCode(ShellErrorCode.notSupported),
    );
  });

  test('sqlite consent store', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('consent');
    addTearDown(() => dir.delete(recursive: true));
    final store = SqliteAuthConsentStore(
      factory: databaseFactoryFfi,
      path: '${dir.path}/consent.db',
    );

    expect(await store.granted('u1', 'events'), isEmpty);
    await store.grant('u1', 'events', ['profile']);
    await store.grant('u1', 'shop', []);
    expect(await store.granted('u1', 'events'), {'', 'profile'});

    await store.revoke('u1', miniAppId: 'events');
    expect(await store.granted('u1', 'events'), isEmpty);
    expect(await store.granted('u1', 'shop'), {''});

    await store.revoke('u1');
    expect(await store.granted('u1', 'shop'), isEmpty);
  });
}
