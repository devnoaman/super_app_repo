import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app(String id, {List<String> permissions = const ['drafts']}) =>
    MiniAppEntity(
      id: id,
      name: id,
      url: 'https://$id.example.com',
      version: '1.0.0',
      requiredVersion: '1.0.0',
      requiredPermissions: permissions,
      apiKey: 'key',
      primaryColor: Colors.teal,
    );

AppConfig _user(String id) =>
    AppConfig(userId: id, apiEndpoint: '');

Draft _draft(
  String service,
  String id, {
  DateTime? updatedAt,
  DateTime? expiresAt,
}) => Draft(
  service: service,
  id: id,
  title: 'Draft $id',
  data: {'text': 'hello $id', 'n': 1},
  updatedAt: updatedAt ?? DateTime.now(),
  expiresAt: expiresAt,
);

/// Calls [capability] the way the WebView bridge does (JSON round trip).
Future<Res> _call<Req, Res>(
  ShellCapability<Req, Res> capability,
  Req request, {
  required MiniAppEntity app,
  String user = 'u1',
}) async {
  final response = await CapabilityRegistry.instance.dispatch(
    jsonDecode(jsonEncode(ShellEnvelope.request(capability, request))),
    ShellContext(miniApp: app, currentConfig: () => _user(user)),
    grantedPermissions: app.requiredPermissions.toSet(),
  );
  return ShellEnvelope.decodeResponse(
    capability,
    jsonDecode(jsonEncode(response)),
  );
}

void _storageContract(String name, DraftStorage Function() create) {
  group('$name storage', () {
    late DraftStorage storage;
    const scope = DraftScope(userId: 'u1', miniAppId: 'events');
    setUp(() => storage = create());

    test('put, get, replace and delete', () async {
      await storage.put(scope, _draft('booking', 'a'));
      expect(
        (await storage.get(scope, 'booking', 'a'))?.data['text'],
        'hello a',
      );

      await storage.put(
        scope,
        Draft(
          service: 'booking',
          id: 'a',
          data: const {'text': 'changed'},
          updatedAt: DateTime.now(),
        ),
      );
      expect(
        (await storage.get(scope, 'booking', 'a'))?.data['text'],
        'changed',
      );
      expect(await storage.count(scope), 1);

      expect(await storage.delete(scope, 'booking', 'a'), isTrue);
      expect(await storage.delete(scope, 'booking', 'a'), isFalse);
      expect(await storage.get(scope, 'booking', 'a'), isNull);
    });

    test('lists newest first, per service, and hides expired', () async {
      final t = DateTime(2026);
      await storage.put(scope, _draft('booking', 'old', updatedAt: t));
      await storage.put(
        scope,
        _draft('booking', 'new', updatedAt: t.add(const Duration(hours: 1))),
      );
      await storage.put(scope, _draft('review', 'r', updatedAt: t));
      await storage.put(
        scope,
        _draft(
          'booking',
          'gone',
          expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
        ),
      );

      expect(
        (await storage.list(scope, service: 'booking')).map((d) => d.id),
        ['new', 'old'],
      );
      expect(await storage.list(scope), hasLength(3));
      expect(await storage.get(scope, 'booking', 'gone'), isNull);
      expect(await storage.count(scope), 3);
    });

    test('clear filters by user, mini app and service', () async {
      const other = DraftScope(userId: 'u2', miniAppId: 'events');
      await storage.put(scope, _draft('booking', 'a'));
      await storage.put(scope, _draft('review', 'b'));
      await storage.put(other, _draft('booking', 'c'));

      expect(await storage.clear(userId: 'u1', service: 'review'), 1);
      expect(await storage.clear(userId: 'u1'), 1);
      expect(await storage.list(other), hasLength(1));
      expect(await storage.clear(miniAppId: 'events'), 1);
    });
  });
}

void main() {
  sqfliteFfiInit();

  _storageContract('in-memory', InMemoryDraftStorage.new);
  _storageContract(
    'sqlite',
    () => SqliteDraftStorage(
      factory: databaseFactoryFfiNoIsolate,
      path: '${Directory.systemTemp.createTempSync('drafts').path}/d.db',
    ),
  );

  group('drafts capabilities', () {
    final events = _app('events');
    final shop = _app('shop');

    setUp(() {
      SuperAppDrafts.storage = InMemoryDraftStorage();
      SuperAppDrafts.limits = const DraftLimits();
    });

    test('save, get, list, delete round trip', () async {
      final saved = await _call(
        Capabilities.saveDraft,
        SaveDraftRequest(
          service: 'booking',
          id: 'd1',
          data: {
            'guests': 2,
            'notes': ['x'],
          },
          title: 'Trip',
          schemaVersion: 3,
        ),
        app: events,
      );
      expect(saved.title, 'Trip');

      final draft = await _call(
        Capabilities.getDraft,
        const DraftRef('booking', 'd1'),
        app: events,
      );
      expect(draft?.data, {
        'guests': 2,
        'notes': ['x'],
      });
      expect(draft?.schemaVersion, 3);

      final list = await _call(Capabilities.listDrafts, 'booking', app: events);
      expect(list.single.id, 'd1');

      expect(
        await _call(
          Capabilities.deleteDraft,
          const DraftRef('booking', 'd1'),
          app: events,
        ),
        isTrue,
      );
      expect(
        await _call(
          Capabilities.getDraft,
          const DraftRef('booking', 'd1'),
          app: events,
        ),
        isNull,
      );
    });

    test('mini apps and users cannot see each other\'s drafts', () async {
      await _call(
        Capabilities.saveDraft,
        const SaveDraftRequest(service: 'booking', id: 'd1', data: {'a': 1}),
        app: events,
      );
      expect(
        await _call(
          Capabilities.getDraft,
          const DraftRef('booking', 'd1'),
          app: shop,
        ),
        isNull,
      );
      expect(
        await _call(
          Capabilities.getDraft,
          const DraftRef('booking', 'd1'),
          app: events,
          user: 'u2',
        ),
        isNull,
      );
      expect(await _call(Capabilities.clearDrafts, null, app: shop), 0);
      expect(
        await _call(Capabilities.listDrafts, null, app: events),
        hasLength(1),
      );
    });

    test('requires the drafts permission', () async {
      expect(
        () => _call(
          Capabilities.listDrafts,
          null,
          app: _app('events', permissions: const []),
        ),
        throwsA(
          isA<ShellException>().having(
            (e) => e.code,
            'code',
            ShellErrorCode.permissionDenied,
          ),
        ),
      );
    });

    test('enforces size, count and key limits', () async {
      SuperAppDrafts.limits = const DraftLimits(
        maxDraftBytes: 50,
        maxDraftsPerMiniApp: 1,
        maxKeyLength: 5,
      );
      Future<DraftInfo> save(String id, Map<String, Object?> data) => _call(
        Capabilities.saveDraft,
        SaveDraftRequest(service: 'b', id: id, data: data),
        app: events,
      );
      final failed = throwsA(isA<ShellException>());

      expect(() => save('big', {'text': 'x' * 100}), failed);
      expect(() => save('toolong', {}), failed);
      await save('a', {'v': 1});
      await save('a', {'v': 2}); // replacing doesn't count as a new draft
      expect(() => save('b', {'v': 1}), failed);
    });

    test('ttl expires drafts', () async {
      await _call(
        Capabilities.saveDraft,
        const SaveDraftRequest(
          service: 'b',
          id: 'a',
          data: {},
          ttl: Duration(milliseconds: 1),
        ),
        app: events,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(
        await _call(
          Capabilities.getDraft,
          const DraftRef('b', 'a'),
          app: events,
        ),
        isNull,
      );
    });
  });
}
