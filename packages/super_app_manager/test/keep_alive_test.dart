import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/src/keep_alive/super_app_keep_alive.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app(String id, {String version = '1.0.0'}) => MiniAppEntity(
  id: id,
  name: id,
  url: 'https://$id.example.com',
  version: version,
  requiredVersion: '1.0.0',
  requiredPermissions: const ['camera'],
  primaryColor: Colors.teal,
);

ParkedMiniApp _parked(MiniAppEntity app, {String user = 'u1'}) =>
    ParkedMiniApp(
      miniApp: app,
      userId: user,
      keepAlive: InAppWebViewKeepAlive(),
      bundleServer: null,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SuperAppKeepAlive.duration = const Duration(minutes: 3);
    SuperAppKeepAlive.maxEntries = 3;
  });
  tearDown(() async {
    SuperAppCallSession.clear();
    await SuperAppKeepAlive.clear();
  });

  test('reopening the same mini app for the same user reuses it once', () {
    final app = _app('events');
    final parked = _parked(app);
    KeepAliveRegistry.park(parked);

    expect(SuperAppKeepAlive.isParked('events'), isTrue);
    expect(KeepAliveRegistry.take(app, 'u1'), same(parked));
    expect(SuperAppKeepAlive.isParked('events'), isFalse);
    expect(KeepAliveRegistry.take(app, 'u1'), isNull);
  });

  test('another user or a changed catalog entry starts fresh', () {
    final app = _app('events');
    KeepAliveRegistry.park(_parked(app));
    expect(KeepAliveRegistry.take(app, 'u2'), isNull);
    expect(SuperAppKeepAlive.isParked('events'), isFalse);

    KeepAliveRegistry.park(_parked(app));
    expect(KeepAliveRegistry.take(_app('events', version: '1.1.0'), 'u1'),
        isNull);
  });

  test('keeps at most maxEntries, dropping the longest parked', () {
    SuperAppKeepAlive.maxEntries = 2;
    for (final id in ['a', 'b', 'c']) {
      KeepAliveRegistry.park(_parked(_app(id)));
    }
    expect(SuperAppKeepAlive.isParked('a'), isFalse);
    expect(SuperAppKeepAlive.isParked('b'), isTrue);
    expect(SuperAppKeepAlive.isParked('c'), isTrue);
  });

  test('expires after duration', () async {
    SuperAppKeepAlive.duration = const Duration(milliseconds: 20);
    KeepAliveRegistry.park(_parked(_app('events')));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(SuperAppKeepAlive.isParked('events'), isFalse);
  });

  test('clear stops one or every parked mini app', () async {
    KeepAliveRegistry.park(_parked(_app('a')));
    KeepAliveRegistry.park(_parked(_app('b')));
    await SuperAppKeepAlive.clear(miniAppId: 'a');
    expect(SuperAppKeepAlive.isParked('a'), isFalse);
    expect(SuperAppKeepAlive.isParked('b'), isTrue);
    await SuperAppKeepAlive.clear();
    expect(SuperAppKeepAlive.isParked('b'), isFalse);
  });

  test('a pinned mini app stays past the keep-alive duration', () async {
    SuperAppKeepAlive.duration = const Duration(milliseconds: 20);
    KeepAliveRegistry.pin('events');
    KeepAliveRegistry.park(_parked(_app('events')));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(SuperAppKeepAlive.isParked('events'), isTrue);
  });

  test('a live call keeps its page when the catalog entry changed', () {
    final app = _app('events');
    SuperAppCallSession.setActive('events', true);
    final parked = _parked(app);
    KeepAliveRegistry.park(parked);
    expect(
      KeepAliveRegistry.take(_app('events', version: '1.1.0'), 'u1'),
      same(parked),
    );
  });

  test('a live call is not expired', () async {
    SuperAppKeepAlive.duration = const Duration(milliseconds: 20);
    SuperAppCallSession.setActive('events', true);
    KeepAliveRegistry.park(_parked(_app('events')));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(SuperAppKeepAlive.isParked('events'), isTrue);

    SuperAppCallSession.setActive('events', false);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(SuperAppKeepAlive.isParked('events'), isFalse);
  });

  test('a live call is not dropped when over maxEntries', () {
    SuperAppKeepAlive.maxEntries = 1;
    SuperAppCallSession.setActive('events', true);
    KeepAliveRegistry.park(_parked(_app('events')));
    KeepAliveRegistry.park(_parked(_app('shop')));
    expect(SuperAppKeepAlive.isParked('events'), isTrue);
    expect(SuperAppKeepAlive.isParked('shop'), isFalse);
  });

  test('a parked mini app gets no UI context', () {
    final key = GlobalKey<NavigatorState>();
    ShellContext.navigatorKey = key;
    addTearDown(() => ShellContext.navigatorKey = null);
    final app = _app('events');
    KeepAliveRegistry.park(_parked(app));
    expect(ShellContext(miniApp: app).context, isNull);
  });
}
