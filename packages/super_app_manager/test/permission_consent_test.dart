import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/capabilities/capability_handler.dart';
import 'package:super_app_manager/src/capabilities/capability_registry.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app() => MiniAppEntity(
  id: 'events',
  name: 'Events',
  url: 'https://events.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const ['scan'],
  primaryColor: Colors.teal,
);

class _FakeScan extends CapabilityHandler<void, String> {
  @override
  ShellCapability<void, String> get capability => Capabilities.scanQr;

  @override
  Future<String?> handle(ShellContext ctx, void request) async => 'ok';
}

Future<String> _scan(MiniAppEntity app) async {
  final response = await CapabilityRegistry([_FakeScan()]).dispatch(
    jsonDecode(jsonEncode(ShellEnvelope.request(Capabilities.scanQr, null))),
    ShellContext(
      miniApp: app,
      currentConfig: () => const AppConfig(userId: 'u1', apiEndpoint: ''),
    ),
    grantedPermissions: app.requiredPermissions.toSet(),
  );
  return ShellEnvelope.decodeResponse(
    Capabilities.scanQr,
    jsonDecode(jsonEncode(response)),
  );
}

void main() {
  sqfliteFfiInit();

  late MiniAppEntity app;

  setUp(() {
    app = _app();
    SuperAppPermissions.consent = InMemoryPermissionConsentStore();
  });

  test('catalog allow-list still denies undeclared permissions', () async {
    final denied = app.copyWith(requiredPermissions: const []);
    await expectLater(
      _scan(denied),
      throwsA(
        isA<ShellException>().having(
          (e) => e.code,
          'code',
          ShellErrorCode.permissionDenied,
        ),
      ),
    );
  });

  test('prompts until the user has granted the permission', () async {
    await expectLater(
      _scan(app),
      throwsA(isA<ShellException>()),
    );
    await SuperAppPermissions.consent.grant('u1', app.id, 'scan');
    expect(await _scan(app), 'ok');
  });

  test('sqlite store round trip', () async {
    final store = SqlitePermissionConsentStore(
      factory: databaseFactoryFfiNoIsolate,
      path: '${Directory.systemTemp.createTempSync('perm').path}/p.db',
    );
    expect(await store.granted('u1', 'events', 'camera'), isFalse);
    await store.grant('u1', 'events', 'camera');
    await store.grant('u1', 'events', 'microphone');
    expect(await store.granted('u1', 'events', 'camera'), isTrue);
    await store.revokeOne('u1', 'events', 'camera');
    expect(await store.granted('u1', 'events', 'camera'), isFalse);
    expect(await store.granted('u1', 'events', 'microphone'), isTrue);
    await store.revoke('u1', miniAppId: 'events');
    expect(await store.granted('u1', 'events', 'camera'), isFalse);
  });
}
