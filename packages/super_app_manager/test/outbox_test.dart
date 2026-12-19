import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app(String id, {List<String> permissions = const ['outbox']}) =>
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

Future<Res> _call<Req, Res>(
  ShellCapability<Req, Res> capability,
  Req request, {
  required MiniAppEntity app,
  String user = 'u1',
}) async {
  final response = await CapabilityRegistry.instance.dispatch(
    jsonDecode(jsonEncode(ShellEnvelope.request(capability, request))),
    ShellContext(
      miniApp: app,
      currentConfig: () => AppConfig(userId: user, apiEndpoint: ''),
    ),
    grantedPermissions: app.requiredPermissions.toSet(),
  );
  return ShellEnvelope.decodeResponse(
    capability,
    jsonDecode(jsonEncode(response)),
  );
}

void main() {
  final events = _app('events');
  late DateTime now;
  late List<http.Request> requests;
  late List<http.Response Function(http.Request)> responses;

  setUp(() {
    SuperAppOutbox.debugReset();
    SuperAppConnectivity.debugSetOnline(true);
    SuperAppOutbox.storage = InMemoryOutboxStorage();
    SuperAppOutbox.allowUrl = SuperAppOutbox.sameHostAsMiniApp;
    now = DateTime(2026, 1, 1, 12);
    SuperAppOutbox.clock = () => now;
    requests = [];
    responses = [];
    SuperAppOutbox.clientFactory = () => MockClient((request) async {
      requests.add(request);
      return responses.isEmpty
          ? http.Response('ok', 201)
          : responses.removeAt(0)(request);
    });
  });

  tearDown(SuperAppOutbox.debugReset);

  Future<OutboxItem> enqueue(
    String path, {
    String? service,
    String? id,
    int? maxAttempts,
    MiniAppEntity? app,
    String user = 'u1',
  }) async {
    final item = await _call(
      Capabilities.enqueueRequest,
      OutboxRequest(
        url: 'https://api.events.example.com$path',
        headers: {'content-type': 'application/json'},
        body: '{"path":"$path"}',
        service: service,
        id: id,
        maxAttempts: maxAttempts,
      ),
      app: app ?? events,
      user: user,
    );
    await SuperAppOutbox.flush();
    return item;
  }

  Future<List<OutboxItem>> list({MiniAppEntity? app, String user = 'u1'}) =>
      _call(Capabilities.listOutbox, null, app: app ?? events, user: user);

  test('a fresh sign-in is applied when the queued request is sent', () async {
    SuperAppOutbox.authorizer = ({required userId, required miniAppId}) async =>
        {'Authorization': 'Bearer $userId-$miniAppId'};
    await enqueue('/trips', id: 'trip-1');
    await pumpEventQueue();
    expect(requests.single.headers['authorization'], 'Bearer u1-events');
  });

  test('sends right away when online, with an idempotency key', () async {
    final changes = <OutboxChange>[];
    final sub = SuperAppOutbox.changes.listen(changes.add);

    final queued = await enqueue('/feedback', id: 'fb-1');
    expect(queued.status, OutboxStatus.pending);
    await pumpEventQueue();

    expect(requests.single.headers['Idempotency-Key'], 'fb-1');
    expect(requests.single.body, '{"path":"/feedback"}');
    final item = (await list()).single;
    expect(
      (item.status, item.responseStatus, item.attempts),
      (
        OutboxStatus.sent,
        201,
        1,
      ),
    );
    expect(changes.single.item.id, 'fb-1');
    expect((changes.single.userId, changes.single.miniAppId), ('u1', 'events'));
    await sub.cancel();
  });

  test('waits while offline, sends once back online', () async {
    SuperAppConnectivity.debugSetOnline(false);
    await enqueue('/a');
    expect(requests, isEmpty);
    expect((await list()).single.status, OutboxStatus.pending);

    SuperAppConnectivity.debugSetOnline(true);
    await SuperAppOutbox.flush();
    expect(requests, hasLength(1));
    expect((await list()).single.status, OutboxStatus.sent);
  });

  test('retries server errors with backoff', () async {
    responses.add((_) => http.Response('busy', 503));
    await enqueue('/a');

    var item = (await list()).single;
    expect(
      (item.status, item.attempts, item.lastError),
      (
        OutboxStatus.pending,
        1,
        'HTTP 503',
      ),
    );
    expect(item.nextAttemptAt!.isAfter(now), isTrue);

    await SuperAppOutbox.flush();
    expect(requests, hasLength(1), reason: 'not due yet');

    // Listed times are JSON (milliseconds); step past the stored one.
    now = item.nextAttemptAt!.add(const Duration(seconds: 1));
    await SuperAppOutbox.flush();
    item = (await list()).single;
    expect((item.status, item.attempts), (OutboxStatus.sent, 2));
  });

  test('honors Retry-After', () async {
    responses.add(
      (_) => http.Response('slow down', 429, headers: {'retry-after': '120'}),
    );
    await enqueue('/a');
    expect(
      (await list()).single.nextAttemptAt,
      now.add(const Duration(seconds: 120)),
    );
  });

  test('does not send to a disallowed redirect target', () async {
    final hosts = <String>[];
    SuperAppOutbox.clientFactory = () => MockClient((request) async {
      requests.add(request);
      hosts.add(request.url.host);
      expect(request.followRedirects, isFalse);
      if (request.url.host == 'evil.example.org') {
        return http.Response('stolen', 200);
      }
      return http.Response(
        '',
        307,
        headers: {'location': 'https://evil.example.org/collect'},
      );
    });

    await enqueue('/a');
    await SuperAppOutbox.flush(force: true);

    expect(hosts, ['api.events.example.com']);
    final item = (await list()).single;
    expect(
      (item.status, item.attempts, item.responseStatus, item.lastError),
      (
        OutboxStatus.failed,
        1,
        307,
        'HTTP 307 redirect refused (to https://evil.example.org/collect)',
      ),
    );
  });

  test('drops credentials on a same-host different-port redirect', () async {
    SuperAppOutbox.allowUrl = (_, url) => url.host == 'api.events.example.com';
    SuperAppOutbox.clientFactory = () => MockClient((request) async {
      requests.add(request);
      expect(request.followRedirects, isFalse);
      if (request.url.port == 443) {
        expect(request.headers['authorization'], 'Bearer secret');
        expect(request.headers['cookie'], 'sid=1');
        return http.Response(
          '',
          307,
          headers: {'location': 'https://api.events.example.com:8443/b'},
        );
      }
      expect(request.url.port, 8443);
      expect(request.headers['authorization'], isNull);
      expect(request.headers['cookie'], isNull);
      expect(request.body, '{"secret":1}');
      return http.Response('ok', 201);
    });

    await SuperAppOutbox.enqueue(
      userId: 'u1',
      miniAppId: 'events',
      miniApp: events,
      request: const OutboxRequest(
        url: 'https://api.events.example.com/a',
        headers: {
          'authorization': 'Bearer secret',
          'cookie': 'sid=1',
          'content-type': 'application/json',
        },
        body: '{"secret":1}',
      ),
    );
    await SuperAppOutbox.flush(force: true);

    expect(requests.map((r) => r.url.port), [443, 8443]);
    final item = (await SuperAppOutbox.storage.list()).single.item;
    expect((item.status, item.responseStatus), (OutboxStatus.sent, 201));
  });

  test('follows a redirect to an allowed host', () async {
    SuperAppOutbox.clientFactory = () => MockClient((request) async {
      requests.add(request);
      expect(request.followRedirects, isFalse);
      if (request.url.path == '/a') {
        return http.Response(
          '',
          307,
          headers: {'location': 'https://api.events.example.com/b'},
        );
      }
      expect(request.method, 'POST');
      expect(request.body, '{"path":"/a"}');
      return http.Response('redirected-ok', 201);
    });

    await enqueue('/a');
    await SuperAppOutbox.flush(force: true);

    expect(requests.map((r) => r.url.path), ['/a', '/b']);
    expect(
      requests.map((r) => r.url.host).toSet(),
      {'api.events.example.com'},
    );
    final item = (await list()).single;
    expect(
      (item.status, item.responseStatus, item.responseBody),
      (OutboxStatus.sent, 201, 'redirected-ok'),
    );
  });

  test('a real client never reaches a redirect target', () async {
    final disallowed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var disallowedHits = 0;
    disallowed.listen((request) {
      disallowedHits++;
      request.response.close();
    });
    final allowed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    allowed.listen((request) async {
      await request.drain<void>();
      request.response
        ..statusCode = HttpStatus.temporaryRedirect
        ..headers.set(
          'location',
          'http://127.0.0.1:${disallowed.port}/collect',
        );
      await request.response.close();
    });
    addTearDown(() async {
      await allowed.close(force: true);
      await disallowed.close(force: true);
    });

    SuperAppOutbox.clientFactory = http.Client.new;
    SuperAppOutbox.allowUrl = (_, url) => url.port == allowed.port;
    await SuperAppOutbox.enqueue(
      userId: 'u1',
      miniAppId: 'events',
      request: OutboxRequest(
        url: 'http://127.0.0.1:${allowed.port}/a',
        method: 'POST',
        body: '{"secret":1}',
      ),
    );
    await SuperAppOutbox.flush(force: true);

    expect(disallowedHits, 0);
    final item = (await SuperAppOutbox.storage.list()).single.item;
    expect((item.status, item.responseStatus), (OutboxStatus.failed, 307));
  });

  test('an allowed redirect is delivered to the next host', () async {
    final destHits = <String>[];
    final dest = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dest.listen((request) async {
      destHits.add(await utf8.decodeStream(request));
      request.response
        ..statusCode = 201
        ..write('ok');
      await request.response.close();
    });
    final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin.listen((request) async {
      await request.drain<void>();
      request.response
        ..statusCode = HttpStatus.temporaryRedirect
        ..headers.set('location', 'http://127.0.0.1:${dest.port}/b');
      await request.response.close();
    });
    addTearDown(() async {
      await origin.close(force: true);
      await dest.close(force: true);
    });

    SuperAppOutbox.clientFactory = http.Client.new;
    SuperAppOutbox.allowUrl = (_, url) =>
        url.host == '127.0.0.1' &&
        (url.port == origin.port || url.port == dest.port);
    await SuperAppOutbox.enqueue(
      userId: 'u1',
      miniAppId: 'events',
      miniApp: events,
      request: OutboxRequest(
        url: 'http://127.0.0.1:${origin.port}/a',
        method: 'POST',
        body: '{"secret":1}',
      ),
    );
    await SuperAppOutbox.flush(force: true);

    expect(destHits, ['{"secret":1}']);
    final item = (await SuperAppOutbox.storage.list()).single.item;
    expect(
      (item.status, item.responseStatus, item.responseBody),
      (
        OutboxStatus.sent,
        201,
        'ok',
      ),
    );
  });

  test('client errors fail without retrying', () async {
    responses.add((_) => http.Response('{"error":"bad"}', 422));
    await enqueue('/a');
    final item = (await list()).single;
    expect(
      (item.status, item.responseStatus, item.responseBody),
      (
        OutboxStatus.failed,
        422,
        '{"error":"bad"}',
      ),
    );
  });

  test('gives up after maxAttempts', () async {
    responses.addAll([
      (_) => throw const SocketException('down'),
      (_) => throw const SocketException('down'),
    ]);
    await enqueue('/a', maxAttempts: 2);
    now = (await list()).single.nextAttemptAt!.add(const Duration(seconds: 1));
    await SuperAppOutbox.flush();
    final item = (await list()).single;
    expect((item.status, item.attempts), (OutboxStatus.failed, 2));
    expect(item.lastError, contains('down'));
  });

  test('keeps order within a service', () async {
    SuperAppConnectivity.debugSetOnline(false);
    await enqueue('/1', service: 'chat');
    now = now.add(const Duration(milliseconds: 1));
    await enqueue('/2', service: 'chat');
    now = now.add(const Duration(milliseconds: 1));
    await enqueue('/other', service: 'likes');

    responses.add((_) => http.Response('busy', 503));
    SuperAppConnectivity.debugSetOnline(true);
    await SuperAppOutbox.flush();
    expect(requests.map((r) => r.url.path), ['/1', '/other']);

    now = now.add(const Duration(hours: 1));
    await SuperAppOutbox.flush();
    expect(requests.map((r) => r.url.path), ['/1', '/other', '/1', '/2']);
  });

  test('replacing a pending id keeps one item', () async {
    SuperAppConnectivity.debugSetOnline(false);
    await enqueue('/a', id: 'x');
    await enqueue('/b', id: 'x');
    final items = await list();
    expect(items.single.url, endsWith('/b'));
  });

  test('only hosts the shell allows', () async {
    await expectLater(
      _call(
        Capabilities.enqueueRequest,
        const OutboxRequest(url: 'https://evil.example.org/steal'),
        app: events,
      ),
      throwsA(
        isA<ShellException>().having(
          (e) => e.code,
          'code',
          ShellErrorCode.permissionDenied,
        ),
      ),
    );

    SuperAppOutbox.allowUrl = (app, url) => url.host == 'evil.example.org';
    final item = await _call(
      Capabilities.enqueueRequest,
      const OutboxRequest(url: 'https://evil.example.org/fine'),
      app: events,
    );
    expect(item.url, 'https://evil.example.org/fine');
  });

  test('needs the outbox permission', () async {
    await expectLater(
      _call(
        Capabilities.listOutbox,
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

  test('scoped by user and mini app; remove and flush', () async {
    SuperAppConnectivity.debugSetOnline(false);
    final shop = _app('shop');
    await enqueue('/a', id: 'a');
    await enqueue('/b', id: 'b', user: 'u2');
    await _call(
      Capabilities.enqueueRequest,
      const OutboxRequest(url: 'https://shop.example.com/c', id: 'c'),
      app: shop,
    );

    expect((await list()).map((i) => i.id), ['a']);
    expect((await list(user: 'u2')).map((i) => i.id), ['b']);
    expect((await list(app: shop)).map((i) => i.id), ['c']);

    expect(
      await _call(Capabilities.removeOutboxItem, 'b', app: events),
      isFalse,
    );
    expect(
      await _call(Capabilities.removeOutboxItem, 'b', app: events, user: 'u2'),
      isTrue,
    );

    // Reconnecting flushes once; the forced flush then retries early.
    responses.addAll(
      List.filled(4, (_) => http.Response('busy', 503)),
    );
    SuperAppConnectivity.debugSetOnline(true);
    await SuperAppOutbox.flush();
    final pending = await _call(Capabilities.flushOutbox, null, app: events);
    expect(pending, 1);
  });

  group('SqliteOutboxStorage', () {
    late Directory dir;
    late SqliteOutboxStorage storage;

    setUp(() async {
      sqfliteFfiInit();
      dir = await Directory.systemTemp.createTemp('outbox');
      storage = SqliteOutboxStorage(
        factory: databaseFactoryFfi,
        path: '${dir.path}/outbox.db',
      );
    });

    tearDown(() => dir.delete(recursive: true));

    OutboxEntry entry(String id, OutboxStatus status, DateTime at) =>
        OutboxEntry(
          userId: 'u1',
          miniAppId: 'events',
          headers: const {'authorization': 'Bearer t'},
          body: 'b-$id',
          maxAttempts: 3,
          item: OutboxItem(
            id: id,
            service: 'chat',
            method: 'POST',
            url: 'https://x/$id',
            status: status,
            attempts: 0,
            createdAt: at,
            updatedAt: at,
          ),
        );

    test('round trips and filters', () async {
      final t = DateTime(2026, 1, 1);
      await storage.put(entry('a', OutboxStatus.pending, t));
      await storage.put(
        entry('b', OutboxStatus.sent, t.add(const Duration(minutes: 1))),
      );

      final a = await storage.get('u1', 'events', 'a');
      expect(
        (a!.body, a.headers['authorization'], a.maxAttempts),
        (
          'b-a',
          'Bearer t',
          3,
        ),
      );
      expect(
        (await storage.list(
          status: OutboxStatus.pending,
        )).map((e) => e.item.id),
        ['a'],
      );
      expect((await storage.list(userId: 'u1')).map((e) => e.item.id), [
        'a',
        'b',
      ]);
      expect(await storage.countPending('u1', 'events'), 1);

      expect(
        await storage.clear(
          status: OutboxStatus.sent,
          updatedBefore: t.add(const Duration(hours: 1)),
        ),
        1,
      );
      expect(await storage.delete('u1', 'events', 'a'), isTrue);
      expect(await storage.list(), isEmpty);
    });
  });
}
