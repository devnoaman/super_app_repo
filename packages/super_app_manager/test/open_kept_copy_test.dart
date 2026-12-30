import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:super_app_manager/src/offline/kept_copy_watch.dart';
import 'package:super_app_manager/super_app_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('an online open', () {
    late Directory root;
    late Map<String, List<int>> served;
    late int downloads;
    late OfflineBundleStore before;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('kept');
      served = {};
      downloads = 0;
      before = SuperAppOffline.store;
      SuperAppOffline.store = OfflineBundleStore(
        root: () async => root,
        client: MockClient((request) async {
          final body = served[request.url.path];
          if (body == null) return http.Response('missing', 404);
          downloads++;
          return http.Response.bytes(body, 200);
        }),
      );
      SuperAppOffline.openInstalled = (_, _) => true;
      SuperAppConnectivity.debugSetOnline(true);
    });

    tearDown(() async {
      SuperAppOffline.store = before;
      SuperAppOffline.openInstalled = null;
      SuperAppConnectivity.debugSetOnline(true);
      await root.delete(recursive: true);
    });

    MiniAppEntity app(String? version) {
      OfflineBundle? pack;
      if (version != null) {
        final archive = Archive()
          ..add(ArchiveFile.string('index.html', '<html>$version</html>'));
        final zip = ZipEncoder().encodeBytes(archive);
        served['/$version.zip'] = zip;
        pack = OfflineBundle(
          url: 'https://cdn.example.com/$version.zip',
          version: version,
          sha256: sha256.convert(zip).toString(),
        );
      }
      return MiniAppEntity(
        id: 'events',
        name: 'Events',
        url: 'https://events.example.com',
        version: '1.0.0',
        requiredVersion: '1.0.0',
        requiredPermissions: const [],
        primaryColor: Colors.teal,
        offline: pack,
      );
    }

    /// Waits for the fetch that an open started behind the page.
    Future<void> fetched(MiniAppEntity app) async =>
        SuperAppOffline.store.install(app.id, app.offline!);

    test('uses the URL unless the host allows the copy', () async {
      SuperAppOffline.openInstalled = null;
      await SuperAppOffline.install(app('1'));

      expect(await SuperAppOffline.prepare(app('1')), isNull);
    });

    test('starts from the copy on the phone, with nothing to fetch', () async {
      await SuperAppOffline.install(app('1'));
      expect(downloads, 1);

      final server = await SuperAppOffline.prepare(app('1'));

      expect(server?.bundle.version, '1');
      expect(downloads, 1);
    });

    test('starts from an older copy and fetches the newer one behind it', () async {
      await SuperAppOffline.install(app('1'));
      final newer = app('2');

      expect((await SuperAppOffline.prepare(newer))?.bundle.version, '1');
      await fetched(newer);
      expect((await SuperAppOffline.prepare(newer))?.bundle.version, '2');
      expect(downloads, 2);
    });

    test('uses the URL when the host turns the older copy down, and still '
        'fetches the newer one', () async {
      await SuperAppOffline.install(app('1'));
      SuperAppOffline.openInstalled = (miniApp, kept) =>
          kept.version == miniApp.offline?.version;
      final newer = app('2');

      expect(await SuperAppOffline.prepare(newer), isNull);
      await fetched(newer);
      expect((await SuperAppOffline.prepare(newer))?.bundle.version, '2');
    });

    test('uses the URL when nothing is on the phone yet', () async {
      final first = app('1');

      expect(await SuperAppOffline.prepare(first), isNull);
      await fetched(first);
      expect((await SuperAppOffline.prepare(first))?.bundle.version, '1');
    });

    test('uses the URL when the catalog no longer declares a pack', () async {
      await SuperAppOffline.install(app('1'));

      expect(await SuperAppOffline.prepare(app(null)), isNull);
    });

    test('passes over a copy that did not start, for a day', () async {
      final installed = await SuperAppOffline.install(app('1'));
      final store = SuperAppOffline.store;
      await store.markBroken(installed!);

      expect(await SuperAppOffline.prepare(app('1')), isNull);
      // Not fetched again: it would be the same copy.
      expect(downloads, 1);

      final longAgo = DateTime.now().subtract(const Duration(hours: 25));
      await File(
        '${installed.directory.path}/.broken',
      ).writeAsString(longAgo.toIso8601String());
      expect((await SuperAppOffline.prepare(app('1')))?.bundle.version, '1');
    });

    test('a copy that was silent once is tried again, twice is broken', () async {
      final installed = await SuperAppOffline.install(app('1'));
      final store = SuperAppOffline.store;

      await store.markSilent(installed!);
      expect((await SuperAppOffline.prepare(app('1')))?.bundle.version, '1');

      await store.markSilent(installed);
      expect(await SuperAppOffline.prepare(app('1')), isNull);
    });

    test('a copy that starts in between is never broken', () async {
      final installed = await SuperAppOffline.install(app('1'));
      final store = SuperAppOffline.store;

      for (var i = 0; i < 3; i++) {
        await store.markSilent(installed!);
        await store.markStarted(installed);
      }
      expect((await SuperAppOffline.prepare(app('1')))?.bundle.version, '1');
    });

    test('a newer copy is not passed over for the broken one', () async {
      final installed = await SuperAppOffline.install(app('1'));
      await SuperAppOffline.store.markBroken(installed!);
      await SuperAppOffline.install(app('2'));

      expect((await SuperAppOffline.prepare(app('2')))?.bundle.version, '2');
    });

    test('without internet even a broken copy is tried', () async {
      final installed = await SuperAppOffline.install(app('1'));
      await SuperAppOffline.store.markBroken(installed!);
      SuperAppConnectivity.debugSetOnline(false);

      expect((await SuperAppOffline.prepare(app('1')))?.bundle.version, '1');
    });

    test('a half-finished install is never opened', () async {
      final installed = await SuperAppOffline.install(app('1'));
      await File('${installed!.directory.path}/.complete').delete();

      expect(await SuperAppOffline.prepare(app('1')), isNull);
      await fetched(app('1'));
      expect((await SuperAppOffline.prepare(app('1')))?.bundle.version, '1');
    });
  });

  group('KeptCopyWatch', () {
    late int silent;
    late KeptCopyWatch watch;
    const second = Duration(seconds: 1);

    setUp(() {
      silent = 0;
      watch = KeptCopyWatch(onSilent: () => silent++);
    });

    testWidgets('speaks once the page was silent for the whole time', (
      tester,
    ) async {
      watch
        ..arm()
        ..loadStarted();

      await tester.pump(KeptCopyWatch.timeout - second);
      expect(silent, 0);
      await tester.pump(second);
      expect(silent, 1);
      await tester.pump(KeptCopyWatch.timeout * 3);
      expect(silent, 1);
      watch.stop();
    });

    testWidgets('a phone that is slow to begin loading loses no time', (
      tester,
    ) async {
      watch.arm();
      await tester.pump(KeptCopyWatch.timeout * 4);
      expect(silent, 0);

      watch.loadStarted();
      await tester.pump(KeptCopyWatch.timeout - second);
      expect(silent, 0);
      await tester.pump(second);
      expect(silent, 1);
      watch.stop();
    });

    // The real clock: a test's own clock never misses a second.
    test('time in which the app got no turn does not count', () async {
      final before = KeptCopyWatch.timeout;
      KeptCopyWatch.timeout = second * 3;
      addTearDown(() => KeptCopyWatch.timeout = before);
      watch
        ..arm()
        ..loadStarted();

      // The app is held up for longer than the whole wait.
      sleep(second * 4);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(silent, 0);
      await Future<void>.delayed(second * 3);
      expect(silent, 1);
      watch.stop();
    });

    testWidgets('a page that keeps reloading itself is not given more', (
      tester,
    ) async {
      watch
        ..arm()
        ..loadStarted();
      for (var i = 1; i < KeptCopyWatch.timeout.inSeconds; i++) {
        await tester.pump(second);
        watch.loadStarted();
      }
      expect(silent, 0);
      await tester.pump(second);
      expect(silent, 1);
      watch.stop();
    });

    testWidgets('says nothing about a page that started', (tester) async {
      watch
        ..arm()
        ..loadStarted();
      await tester.pump(second);
      watch
        ..stop()
        // The app comes back to a page that has long started, and the page
        // goes somewhere.
        ..resume()
        ..loadStarted();

      await tester.pump(KeptCopyWatch.timeout * 3);
      expect(silent, 0);
    });

    testWidgets('does not count the time the app is off screen', (
      tester,
    ) async {
      watch
        ..arm()
        ..loadStarted();
      await tester.pump(second * 5);
      watch.pause();
      await tester.pump(const Duration(minutes: 10));
      expect(silent, 0);

      watch.resume();
      await tester.pump(KeptCopyWatch.timeout - second);
      expect(silent, 0);
      await tester.pump(second);
      expect(silent, 1);
      watch.stop();
    });

    testWidgets('loading that began off screen waits for the app', (
      tester,
    ) async {
      watch
        ..arm()
        ..pause()
        ..loadStarted();
      await tester.pump(KeptCopyWatch.timeout * 3);
      expect(silent, 0);

      watch.resume();
      await tester.pump(KeptCopyWatch.timeout);
      expect(silent, 1);
      watch.stop();
    });
  });
}
