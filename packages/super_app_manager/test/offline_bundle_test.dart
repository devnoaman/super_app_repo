import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:super_app_manager/src/utils/external_link_policy.dart';
import 'package:super_app_manager/super_app_manager.dart';

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  files.forEach(
    (name, content) => archive.add(ArchiveFile.string(name, content)),
  );
  return ZipEncoder().encodeBytes(archive);
}

String _sha(List<int> bytes) => sha256.convert(bytes).toString();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Map<String, Uint8List> served;
  late int downloads;
  late OfflineBundleStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('bundles');
    served = {};
    downloads = 0;
    store = OfflineBundleStore(
      root: () async => root,
      client: MockClient((request) async {
        final body = served[request.url.path];
        if (body == null) return http.Response('missing', 404);
        final etag = sha256.convert(body).toString();
        if (request.method == 'HEAD') {
          return http.Response('', 200, headers: {'etag': etag});
        }
        downloads++;
        return http.Response.bytes(body, 200, headers: {'etag': etag});
      }),
    );
  });

  tearDown(() => root.delete(recursive: true));

  OfflineBundle publish(String version, Map<String, String> files) {
    final zip = _zip(files);
    served['/$version.zip'] = zip;
    return OfflineBundle(
      url: 'https://cdn.example.com/$version.zip',
      version: version,
      sha256: _sha(zip),
    );
  }

  group('OfflineBundleStore', () {
    test('installs, then reuses the installed version', () async {
      final bundle = publish('1.0.0', {
        'index.html': '<html>v1</html>',
        'assets/app.js': 'main()',
        '.last_build_id': 'abc',
      });

      final installed = await store.install('events', bundle);
      expect(installed.version, '1.0.0');
      expect(
        File('${installed.directory.path}/assets/app.js').readAsStringSync(),
        'main()',
      );
      expect(
        File('${installed.directory.path}/.last_build_id').existsSync(),
        isFalse,
      );

      await store.install('events', bundle);
      expect(downloads, 1);
      expect(
        (await store.installed('events', version: '1.0.0'))?.version,
        '1.0.0',
      );
    });

    test('concurrent installs of one version share a download', () async {
      final bundle = publish('1.0.0', {'index.html': 'x'});
      await Future.wait([
        store.install('a', bundle),
        store.install('a', bundle),
      ]);
      expect(downloads, 1);
    });

    test('rejects a checksum mismatch and leaves nothing installed', () async {
      final bundle = publish('1.0.0', {'index.html': 'x'});
      final tampered = bundle.copyWith(sha256: _sha(utf8.encode('other')));
      await expectLater(
        store.install('events', tampered),
        throwsA(isA<OfflineBundleException>()),
      );
      expect(await store.installed('events'), isNull);
    });

    test('rejects paths escaping the bundle', () async {
      final bundle = publish('1.0.0', {
        'index.html': 'x',
        '../escape.txt': 'boom',
      });
      await expectLater(
        store.install('events', bundle),
        throwsA(isA<OfflineBundleException>()),
      );
      expect(File('${root.parent.path}/escape.txt').existsSync(), isFalse);
      expect(await store.installed('events'), isNull);
    });

    test('requires index.html at the root', () async {
      final bundle = publish('1.0.0', {'web/index.html': 'x'});
      await expectLater(
        store.install('events', bundle),
        throwsA(isA<OfflineBundleException>()),
      );
    });

    test('keeps the current and previous version only', () async {
      for (final v in ['1', '2', '3']) {
        await store.install('events', publish(v, {'index.html': v}));
      }
      expect(
        await store.installed('events', version: '1'),
        isNot(
          predicate<InstalledBundle?>((b) => b?.version == '1'),
        ),
      );
      expect((await store.installed('events', version: '2'))?.version, '2');
      expect((await store.installed('events'))?.version, '3');
    });

    test('resolveInside blocks traversal and hidden files', () {
      const r = '/data/app';
      expect(OfflineBundleStore.resolveInside(r, 'a/b.js'), '/data/app/a/b.js');
      expect(OfflineBundleStore.resolveInside(r, '../x'), isNull);
      expect(OfflineBundleStore.resolveInside(r, 'a/../../x'), isNull);
      expect(OfflineBundleStore.resolveInside(r, '/etc/passwd'), isNull);
      expect(OfflineBundleStore.resolveInside(r, r'a\..\x'), isNull);
      expect(OfflineBundleStore.resolveInside(r, '.complete'), isNull);
      expect(OfflineBundleStore.resolveInside(r, ''), isNull);
    });
  });

  group('MiniAppBundleServer', () {
    late MiniAppBundleServer server;

    setUp(() async {
      final installed = await store.install(
        'events',
        publish('1', {
          'index.html': '<html>',
          'main.dart.js': 'js',
          'canvaskit/canvaskit.wasm': 'wasm',
        }),
      );
      server = MiniAppBundleServer(installed, useHttps: false);
    });

    test('serves files with their MIME type', () async {
      final js = await server.respond(server.origin.resolve('main.dart.js'));
      expect(
        (js.statusCode, js.contentType, utf8.decode(js.data)),
        (
          200,
          'application/javascript',
          'js',
        ),
      );
      final wasm = await server.respond(
        server.origin.resolve('canvaskit/canvaskit.wasm'),
      );
      expect(wasm.contentType, 'application/wasm');
      expect(wasm.isText, isFalse);
    });

    test('serves index.html for the root and for routes', () async {
      for (final path in ['', 'settings/profile']) {
        final res = await server.respond(server.origin.resolve(path));
        expect((res.statusCode, utf8.decode(res.data)), (200, '<html>'));
      }
    });

    test('404s missing assets and the completion marker', () async {
      expect(
        (await server.respond(server.origin.resolve('nope.js'))).statusCode,
        404,
      );
      expect(
        (await server.respond(server.origin.resolve('.complete'))).statusCode,
        404,
      );
      expect(
        (await server.respond(
          Uri.parse('${server.origin}..%2F..%2Fsecret.txt'),
        )).statusCode,
        404,
      );
    });

    test('origin is per mini app; https on Android', () async {
      expect(server.origin.scheme, 'miniapp');
      final https = MiniAppBundleServer(server.bundle, useHttps: true);
      expect(https.origin.scheme, 'https');
      expect(https.origin.host, endsWith('.miniapp.internal'));
      expect(server.handles(server.origin.resolve('x.js')), isTrue);
      expect(server.handles(Uri.parse('https://example.com/x.js')), isFalse);
    });

    test('the iOS fetch script lists bundle files, not hidden ones', () async {
      expect(
        await server.files(),
        unorderedEquals([
          'index.html',
          'main.dart.js',
          'canvaskit/canvaskit.wasm',
        ]),
      );
      final script = await server.customSchemeFetchScript();
      expect(script, contains('"canvaskit/canvaskit.wasm"'));
      expect(script, contains('".wasm":"application/wasm"'));
      expect(script, isNot(contains('.complete')));
    });

    test('a live base href still serves files from the zip root', () async {
      final rooted = MiniAppBundleServer(server.bundle, useHttps: true);
      File('${server.bundle.directory.path}/index.html').writeAsStringSync(
        '<html><base href="/mini-apps/live/events/">',
      );
      expect(rooted.assetPrefix, '/mini-apps/live/events/');
      final js = await rooted.respond(
        rooted.origin.resolve('mini-apps/live/events/main.dart.js'),
      );
      expect(utf8.decode(js.data), 'js');
      expect(
        rooted.startUrl('https://events.example.com/').path,
        '/mini-apps/live/events/index.html',
      );
    });

    test('start URL keeps the remote query and fragment', () {
      final start = server.startUrl(
        'https://events.example.com/app/?lang=ar#/tickets',
      );
      expect(start.path, '/index.html');
      expect(start.query, 'lang=ar');
      expect(start.fragment, '/tickets');
    });

    test('links within the bundle origin stay in the mini app', () {
      final policy = ExternalLinkPolicy(
        Uri.parse('https://events.example.com'),
        localOrigin: server.origin,
      );
      expect(policy.isExternal(server.origin.resolve('page')), isFalse);
      expect(policy.isExternal(Uri.parse('miniapp://other/page')), isTrue);
      expect(
        policy.isExternal(Uri.parse('https://events.example.com/x')),
        isFalse,
      );
    });
  });

  group('live capture', () {
    MiniAppEntity liveApp() => MiniAppEntity.fromJson({
      'id': 'events',
      'name': 'Events',
      'version': '1',
      'required_version': '1',
      'url': 'https://events.example.com/',
      'primary_color': '#00897B',
      'required_permissions': <String>[],
    });

    void publishSite(Map<String, String> files) {
      served.clear();
      files.forEach((path, body) {
        served[path.startsWith('/') ? path : '/$path'] = Uint8List.fromList(
          utf8.encode(body),
        );
      });
    }

    test('packs the live site and serves it next time', () async {
      publishSite({
        'index.html': '<html><script src="main.dart.js"></script></html>',
        'main.dart.js': 'window.app = true;',
        'assets/AssetManifest.json': '{"assets/hi.png":["assets/hi.png"]}',
        'assets/hi.png': 'png',
      });

      SuperAppOffline.store = store;
      SuperAppConnectivity.debugSetOnline(true);
      addTearDown(() {
        SuperAppOffline.store = OfflineBundleStore();
        SuperAppConnectivity.debugSetOnline(true);
      });

      final app = liveApp();
      expect(await SuperAppOffline.prepare(app), isNull);
      final packed = await SuperAppOffline.capture(app);
      expect(packed, isNotNull);
      expect(
        File('${packed!.directory.path}/assets/hi.png').readAsStringSync(),
        'png',
      );

      expect(await SuperAppOffline.prepare(app), isNull);

      SuperAppConnectivity.debugSetOnline(false);
      final server = await SuperAppOffline.prepare(app);
      expect(server, isNotNull);
      final js = await server!.respond(server.origin.resolve('main.dart.js'));
      expect(utf8.decode(js.data), 'window.app = true;');
    });

    test('skips SPA fallbacks and reuses an unchanged capture', () async {
      publishSite({
        'index.html': '<html><script src="main.dart.js"></script></html>',
        'main.dart.js': 'import "missing.wasm";',
        'missing.wasm': '<!DOCTYPE html><html>spa</html>',
      });
      final first = await store.capture(
        'events',
        Uri.parse('https://events.example.com/'),
      );
      expect(
        File('${first.directory.path}/missing.wasm').existsSync(),
        isFalse,
      );
      final before = downloads;
      final second = await store.capture(
        'events',
        Uri.parse('https://events.example.com/'),
      );
      expect(second.directory.path, first.directory.path);
      expect(downloads, before);
    });

    test('loads the captured copy when the device is offline', () async {
      publishSite({
        'index.html': '<html>offline</html>',
        'main.dart.js': 'v1',
      });
      SuperAppOffline.store = store;
      SuperAppConnectivity.debugSetOnline(true);
      addTearDown(() {
        SuperAppOffline.store = OfflineBundleStore();
        SuperAppConnectivity.debugSetOnline(true);
      });

      await SuperAppOffline.capture(liveApp());
      SuperAppConnectivity.debugSetOnline(false);
      served.clear();
      final server = await SuperAppOffline.prepare(liveApp());
      expect(server, isNotNull);
      final html = await server!.respond(server.origin);
      expect(utf8.decode(html.data), '<html>offline</html>');
    });
  });

  test('MiniAppEntity reads the offline bundle from JSON', () {
    final entity = MiniAppEntity.fromJson({
      'id': 'events',
      'name': 'Events',
      'version': '1',
      'required_version': '1',
      'url': 'https://events.example.com',
      'api_key': 'k',
      'primary_color': '#00897B',
      'required_permissions': <String>[],
      'offline': {'url': 'https://cdn/x.zip', 'version': '7', 'sha256': 'ab'},
    });
    expect(entity.offline?.version, '7');
  });
}
