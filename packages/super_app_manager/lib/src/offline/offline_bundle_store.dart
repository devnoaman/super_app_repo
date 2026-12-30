import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';

/// A verified, fully extracted bundle on disk.
class InstalledBundle {
  const InstalledBundle({
    required this.miniAppId,
    required this.version,
    required this.directory,
  });

  final String miniAppId;
  final String version;
  final Directory directory;
}

class OfflineBundleException implements Exception {
  const OfflineBundleException(this.message);

  final String message;

  @override
  String toString() => 'OfflineBundleException: $message';
}

/// Downloads, verifies and installs mini app bundles under
/// `<app support>/mini_apps/<key>/<version>/`.
///
/// A version directory is only used once it has a completion marker, so an
/// interrupted install is never served. The previous version is kept so a
/// mini app that is open while an update installs keeps working.
class OfflineBundleStore {
  OfflineBundleStore({
    Future<Directory> Function()? root,
    http.Client? client,
    this.maxBundleBytes = 100 * 1024 * 1024,
    this.maxExtractedBytes = 300 * 1024 * 1024,
  }) : _root = root ?? _defaultRoot,
       _client = client;

  final Future<Directory> Function() _root;
  final http.Client? _client;
  final int maxBundleBytes;
  final int maxExtractedBytes;

  final _installing = <String, Future<InstalledBundle>>{};

  static const _marker = '.complete';
  static const _brokenMarker = '.broken';
  static const _silentMarker = '.silent';

  /// How long a copy that did not start is passed over while online. Not for
  /// good: the phone may only have been too slow that once.
  static const brokenFor = Duration(days: 1);

  static Future<Directory> _defaultRoot() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'mini_apps'),
  );

  /// A stable key for a mini app id, safe as a directory name and URL host.
  static String keyFor(String miniAppId) =>
      sha256.convert(utf8.encode(miniAppId)).toString().substring(0, 24);

  /// Joins [relative] (a `/`-separated path) onto [root], or returns `null`
  /// if it is absolute, escapes [root], or has a hidden segment.
  static String? resolveInside(String root, String relative) {
    if (relative.contains('\\') || relative.contains('\u0000')) return null;
    if (relative.startsWith('/')) return null;
    final segments = relative.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty || segments.any((s) => s.startsWith('.'))) {
      return null;
    }
    final normalizedRoot = p.normalize(root);
    final full = p.normalize(p.joinAll([normalizedRoot, ...segments]));
    return p.isWithin(normalizedRoot, full) ? full : null;
  }

  static String _versionDirName(String version) =>
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$').hasMatch(version)
      ? version
      : 'v-${keyFor(version)}';

  Future<Directory> _appDir(String miniAppId) async =>
      Directory(p.join((await _root()).path, keyFor(miniAppId)));

  /// Where [miniAppId] lives on disk, including an empty or missing folder.
  Future<String> describe(String miniAppId) async {
    final appDir = await _appDir(miniAppId);
    if (!await appDir.exists()) return 'missing ${appDir.path}';
    final names = <String>[];
    await for (final entity in appDir.list(followLinks: false)) {
      names.add(p.basename(entity.path));
    }
    return '${appDir.path} [${names.join(', ')}]';
  }

  /// The installed bundle for [version], or the most recently installed one
  /// when [version] is null or not installed.
  Future<InstalledBundle?> installed(
    String miniAppId, {
    String? version,
  }) async {
    final appDir = await _appDir(miniAppId);
    if (!await appDir.exists()) return null;

    InstalledBundle? newest;
    DateTime? newestAt;
    await for (final entity in appDir.list(followLinks: false)) {
      if (entity is! Directory || p.basename(entity.path).startsWith('.')) {
        continue;
      }
      final marker = File(p.join(entity.path, _marker));
      if (!await marker.exists()) continue;
      final bundle = InstalledBundle(
        miniAppId: miniAppId,
        version: await marker.readAsString(),
        directory: entity,
      );
      if (version != null && bundle.version == version) return bundle;
      final at = await marker.lastModified();
      if (newestAt == null || at.isAfter(newestAt)) {
        newest = bundle;
        newestAt = at;
      }
    }
    return newest;
  }

  /// Notes that [bundle] was opened and nothing was heard from it. That can
  /// be a phone that was too busy just then, so it is broken only when it
  /// happens twice with no start in between ([markStarted]).
  Future<void> markSilent(InstalledBundle bundle) async {
    final file = File(p.join(bundle.directory.path, _silentMarker));
    try {
      if (await file.exists()) return await markBroken(bundle);
      await file.writeAsString('', flush: true);
    } on FileSystemException {
      // Removed meanwhile, or no room: it is only tried again.
    }
  }

  /// Notes that [bundle] started: it is a good copy.
  Future<void> markStarted(InstalledBundle bundle) async {
    final file = File(p.join(bundle.directory.path, _silentMarker));
    if (await file.exists()) await _deleteQuietly(file);
  }

  /// Notes that [bundle] cannot start.
  Future<void> markBroken(InstalledBundle bundle) async {
    try {
      await File(
        p.join(bundle.directory.path, _brokenMarker),
      ).writeAsString(DateTime.now().toIso8601String(), flush: true);
    } on FileSystemException {
      // Removed meanwhile, or no room: it is only tried again.
    }
  }

  /// Whether [bundle] was found broken within the last [brokenFor].
  Future<bool> isBroken(InstalledBundle bundle) async {
    final file = File(p.join(bundle.directory.path, _brokenMarker));
    try {
      final at = DateTime.tryParse(await file.readAsString());
      if (at == null) return false;
      // The phone's clock may have been set back since.
      return DateTime.now().difference(at).abs() < brokenFor;
    } on FileSystemException {
      return false;
    }
  }

  /// Installs [bundle] unless it is already installed. Concurrent calls for
  /// the same version share one install.
  Future<InstalledBundle> install(String miniAppId, OfflineBundle bundle) {
    final key = '$miniAppId@${bundle.version}';
    // A block body: an arrow would return the removed future itself, and
    // whenComplete would then wait on it forever.
    return _installing[key] ??= _install(miniAppId, bundle).whenComplete(() {
      _installing.remove(key);
    });
  }

  /// Installs a zip that is already on disk. Packs shipped inside the host
  /// use this, so a phone with no connection can still open the current app.
  Future<InstalledBundle> installArchive(
    String miniAppId,
    String version,
    File zip,
  ) async {
    final existing = await installed(miniAppId, version: version);
    if (existing != null && existing.version == version) return existing;

    final appDir = await _appDir(miniAppId);
    await appDir.create(recursive: true);
    final staging = Directory(
      p.join(appDir.path, '.staging-${DateTime.now().microsecondsSinceEpoch}'),
    );
    try {
      await _extract(zip, staging);
      final target = Directory(p.join(appDir.path, _versionDirName(version)));
      if (await target.exists()) await target.delete(recursive: true);
      await staging.rename(target.path);
      await File(
        p.join(target.path, _marker),
      ).writeAsString(version, flush: true);
      await _prune(appDir, keep: target.path);
      return InstalledBundle(
        miniAppId: miniAppId,
        version: version,
        directory: target,
      );
    } catch (_) {
      await _deleteQuietly(staging);
      rethrow;
    }
  }

  Future<InstalledBundle> _install(
    String miniAppId,
    OfflineBundle bundle,
  ) async {
    final existing = await installed(miniAppId, version: bundle.version);
    if (existing != null && existing.version == bundle.version) {
      return existing;
    }

    final appDir = await _appDir(miniAppId);
    await appDir.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final zip = File(p.join(appDir.path, '.download-$stamp.zip'));
    final staging = Directory(p.join(appDir.path, '.staging-$stamp'));
    try {
      try {
        await _download(Uri.parse(bundle.url), zip, bundle.sha256);
        await _extract(zip, staging);
      } finally {
        await _deleteQuietly(zip);
      }

      final target = Directory(
        p.join(appDir.path, _versionDirName(bundle.version)),
      );
      if (await target.exists()) await target.delete(recursive: true);
      await staging.rename(target.path);
      await File(
        p.join(target.path, _marker),
      ).writeAsString(bundle.version, flush: true);

      await _prune(appDir, keep: target.path);
      return InstalledBundle(
        miniAppId: miniAppId,
        version: bundle.version,
        directory: target,
      );
    } catch (_) {
      await _deleteQuietly(staging);
      rethrow;
    }
  }

  static Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      await entity.delete(recursive: true);
    } on FileSystemException {
      // Already gone.
    }
  }

  Future<void> _download(Uri uri, File into, String expectedSha256) async {
    final allowed =
        uri.scheme == 'https' || (kDebugMode && uri.scheme == 'http');
    if (!allowed) {
      throw OfflineBundleException('Bundles must be served over https: $uri');
    }

    final client = _client ?? http.Client();
    try {
      final response = await client.send(http.Request('GET', uri));
      if (response.statusCode != 200) {
        throw OfflineBundleException(
          'HTTP ${response.statusCode} downloading $uri',
        );
      }

      final digest = _DigestSink();
      final hasher = sha256.startChunkedConversion(digest);
      final sink = into.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.stream) {
          received += chunk.length;
          if (received > maxBundleBytes) {
            throw OfflineBundleException(
              'Bundle is larger than $maxBundleBytes bytes: $uri',
            );
          }
          hasher.add(chunk);
          sink.add(chunk);
        }
      } finally {
        await sink.close();
      }
      hasher.close();

      final actual = digest.value.toString();
      if (actual != expectedSha256.trim().toLowerCase()) {
        throw OfflineBundleException(
          'SHA-256 mismatch for $uri: expected $expectedSha256, got $actual',
        );
      }
    } finally {
      if (_client == null) client.close();
    }
  }

  Future<void> _extract(File zip, Directory into) async {
    await into.create(recursive: true);
    final root = into.absolute.path;
    final input = InputFileStream(zip.path);
    try {
      final archive = ZipDecoder().decodeStream(input);
      var extracted = 0;
      for (final entry in archive) {
        if (!entry.isFile || entry.isSymbolicLink) continue;
        final name = entry.name;
        final segments = name.split('/');
        if (name.startsWith('/') ||
            name.contains('\\') ||
            segments.contains('..')) {
          throw OfflineBundleException('Unsafe path in bundle: $name');
        }
        // Hidden files (.DS_Store, .last_build_id) are never served.
        final out = resolveInside(root, name);
        if (out == null) continue;

        extracted += entry.size;
        if (extracted > maxExtractedBytes) {
          throw OfflineBundleException(
            'Bundle expands past $maxExtractedBytes bytes',
          );
        }
        await Directory(p.dirname(out)).create(recursive: true);
        await File(out).writeAsBytes(entry.readBytes() ?? const []);
      }
    } finally {
      await input.close();
    }

    if (!await File(p.join(root, 'index.html')).exists()) {
      throw const OfflineBundleException(
        'Bundle has no index.html at its root',
      );
    }
  }

  /// Keeps [keep] and the newest other complete version; removes the rest
  /// and leftovers from interrupted installs.
  Future<void> _prune(Directory appDir, {required String keep}) async {
    final versions = <(Directory, DateTime)>[];
    final staleBefore = DateTime.now().subtract(const Duration(hours: 1));
    await for (final entity in appDir.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (entity.path == keep) continue;
      if (name.startsWith('.')) {
        final stat = await entity.stat();
        if (stat.modified.isBefore(staleBefore)) {
          await entity.delete(recursive: true);
        }
        continue;
      }
      if (entity is! Directory) continue;
      final marker = File(p.join(entity.path, _marker));
      if (!await marker.exists()) {
        await entity.delete(recursive: true);
        continue;
      }
      versions.add((entity, await marker.lastModified()));
    }
    versions.sort((a, b) => b.$2.compareTo(a.$2));
    for (final (dir, _) in versions.skip(1)) {
      await dir.delete(recursive: true);
    }
  }

  /// Removes every installed version of a mini app.
  Future<void> remove(String miniAppId) async {
    final appDir = await _appDir(miniAppId);
    if (await appDir.exists()) await appDir.delete(recursive: true);
  }

  /// Packs the live mini app at [url] onto disk so the next open can run
  /// without the network. Concurrent calls for the same mini app share one
  /// capture. If the remote entry file has not changed, the installed copy
  /// is reused.
  Future<InstalledBundle> capture(String miniAppId, Uri url) {
    final key = '$miniAppId@live';
    return _installing[key] ??= _capture(miniAppId, url).whenComplete(() {
      _installing.remove(key);
    });
  }

  Future<InstalledBundle> _capture(String miniAppId, Uri url) async {
    final allowed =
        url.scheme == 'https' || (kDebugMode && url.scheme == 'http');
    if (!allowed) {
      throw OfflineBundleException('Live capture must be https: $url');
    }
    final root = url.replace(query: '', fragment: '');
    final origin = root.hasEmptyPath || root.path.endsWith('/')
        ? root
        : root.replace(path: '${p.url.dirname(root.path)}/');

    final owned = _client == null;
    final client = _client ?? http.Client();
    try {
      final fingerprint = await _fingerprint(client, origin);
      if (fingerprint == null) {
        throw OfflineBundleException('No index.html at $origin');
      }
      final existing = await installed(miniAppId, version: fingerprint);
      if (existing != null && existing.version == fingerprint) {
        return existing;
      }

      final appDir = await _appDir(miniAppId);
      await appDir.create(recursive: true);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final staging = Directory(p.join(appDir.path, '.staging-$stamp'));
      await staging.create(recursive: true);
      try {
        await _downloadLiveSite(client, origin, staging);
        if (!await File(p.join(staging.path, 'index.html')).exists()) {
          throw const OfflineBundleException(
            'Live capture has no index.html at its root',
          );
        }

        final target = Directory(
          p.join(appDir.path, _versionDirName(fingerprint)),
        );
        if (await target.exists()) await target.delete(recursive: true);
        await staging.rename(target.path);
        await File(
          p.join(target.path, _marker),
        ).writeAsString(fingerprint, flush: true);
        await _prune(appDir, keep: target.path);
        return InstalledBundle(
          miniAppId: miniAppId,
          version: fingerprint,
          directory: target,
        );
      } catch (_) {
        await _deleteQuietly(staging);
        rethrow;
      }
    } finally {
      if (owned) client.close();
    }
  }

  Future<String?> _fingerprint(http.Client client, Uri origin) async {
    for (final name in [
      'main.dart.js',
      'main.dart.wasm',
      'flutter_bootstrap.js',
      'index.html',
    ]) {
      final uri = origin.resolve(name);
      try {
        final head = await client.head(uri);
        if (head.statusCode == 200 &&
            !_spaFallback(name, head.headers['content-type'], const [])) {
          final tag =
              head.headers['etag'] ?? head.headers['last-modified'] ?? '';
          if (tag.isNotEmpty) {
            return 'live-${keyFor('$name:$tag')}';
          }
        }
      } catch (_) {
        // Some hosts reject HEAD; fall through to GET.
      }
      final bytes = await _getLive(client, uri, name);
      if (bytes != null && bytes.isNotEmpty) {
        return 'live-${sha256.convert(bytes).toString().substring(0, 24)}';
      }
    }
    return null;
  }

  Future<void> _downloadLiveSite(
    http.Client client,
    Uri origin,
    Directory into,
  ) async {
    var frontier = [..._liveSeeds];
    final seen = <String>{};
    var extracted = 0;
    while (frontier.isNotEmpty) {
      final batch = [
        for (final path in frontier)
          if (seen.add(path)) path,
      ];
      frontier = [];
      final discovered = await Future.wait(
        batch.map((path) async {
          final bytes = await _getLive(client, origin.resolve(path), path);
          if (bytes == null) return const <String>[];
          extracted += bytes.length;
          if (extracted > maxExtractedBytes) {
            throw OfflineBundleException(
              'Live capture expands past $maxExtractedBytes bytes',
            );
          }
          final out = resolveInside(into.path, path);
          if (out == null) return const <String>[];
          await Directory(p.dirname(out)).create(recursive: true);
          await File(out).writeAsBytes(bytes, flush: true);
          return _refsIn(origin, path, bytes).toList();
        }),
      );
      frontier.addAll(discovered.expand((paths) => paths));
    }
  }

  Future<List<int>?> _getLive(
    http.Client client,
    Uri uri,
    String relative,
  ) async {
    final allowed =
        uri.scheme == 'https' || (kDebugMode && uri.scheme == 'http');
    if (!allowed) return null;
    final response = await client.get(uri);
    if (response.statusCode != 200) return null;
    if (response.bodyBytes.length > maxBundleBytes) {
      throw OfflineBundleException(
        'File is larger than $maxBundleBytes bytes: $uri',
      );
    }
    if (_spaFallback(
      relative,
      response.headers['content-type'],
      response.bodyBytes,
    )) {
      return null;
    }
    return response.bodyBytes;
  }

  static bool _spaFallback(
    String relative,
    String? contentType,
    List<int> bytes,
  ) {
    final wantsHtml =
        relative.endsWith('.html') ||
        relative.endsWith('.htm') ||
        relative.endsWith('/');
    if (wantsHtml) return false;
    final type = contentType ?? '';
    if (type.contains('text/html')) return true;
    if (bytes.length < 15) return false;
    final head = utf8.decode(bytes.take(32).toList(), allowMalformed: true);
    final trimmed = head.trimLeft().toLowerCase();
    return trimmed.startsWith('<!doctype html') || trimmed.startsWith('<html');
  }

  static Iterable<String> _refsIn(
    Uri origin,
    String relative,
    List<int> bytes,
  ) sync* {
    final ext = p.url.extension(relative).toLowerCase();
    if (!_textExts.contains(ext)) return;
    late final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      return;
    }
    for (final match in _refPattern.allMatches(text)) {
      final raw = match.group(1) ?? match.group(2) ?? match.group(3);
      if (raw == null) continue;
      final path = _resolveRef(origin, relative, raw);
      if (path != null) yield path;
    }
    if (relative.endsWith('AssetManifest.json') ||
        relative.endsWith('AssetManifest.bin.json') ||
        relative.endsWith('FontManifest.json')) {
      yield* _assetPathsInJson(text);
    }
  }

  static String? _resolveRef(Uri origin, String from, String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('#') ||
        trimmed.startsWith('data:') ||
        trimmed.startsWith('blob:') ||
        trimmed.startsWith('javascript:') ||
        trimmed.startsWith('mailto:')) {
      return null;
    }
    final resolved = origin.resolve(from).resolve(trimmed);
    if (resolved.scheme != origin.scheme ||
        resolved.host.toLowerCase() != origin.host.toLowerCase()) {
      return null;
    }
    var path = resolved.path;
    if (path.startsWith('/')) path = path.substring(1);
    if (path.isEmpty || path.endsWith('/')) {
      path = path.isEmpty ? 'index.html' : '${path}index.html';
    }
    if (path.endsWith('.map')) return null;
    if (!_isBundledPath(path)) return null;
    return path;
  }

  static Iterable<String> _assetPathsInJson(String text) sync* {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return;
    }
    Iterable<String> walk(Object? node) sync* {
      if (node is String) {
        final path = node.startsWith('/') ? node.substring(1) : node;
        if (_isBundledPath(path)) {
          yield path;
          if (!path.startsWith('assets/')) yield 'assets/$path';
        }
      } else if (node is List) {
        for (final item in node) {
          yield* walk(item);
        }
      } else if (node is Map) {
        for (final value in node.values) {
          yield* walk(value);
        }
        for (final key in node.keys) {
          if (key is String) yield* walk(key);
        }
      }
    }

    yield* walk(json);
  }

  static bool _isBundledPath(String path) {
    if (path.contains('\\') || path.contains('\u0000')) return false;
    if (path
        .split('/')
        .any(
          (s) => s.isEmpty || s == '.' || s == '..' || s.startsWith('.'),
        )) {
      return false;
    }
    return _assetExts.contains(p.url.extension(path).toLowerCase());
  }

  static const _textExts = {'.html', '.htm', '.js', '.mjs', '.css', '.json'};

  static const _assetExts = {
    '.html',
    '.htm',
    '.js',
    '.mjs',
    '.css',
    '.json',
    '.wasm',
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.avif',
    '.svg',
    '.ico',
    '.ttf',
    '.otf',
    '.woff',
    '.woff2',
    '.txt',
    '.xml',
    '.webmanifest',
    '.bin',
    '.mp3',
    '.wav',
    '.ogg',
    '.mp4',
    '.webm',
  };

  static const _liveSeeds = [
    'index.html',
    'flutter.js',
    'flutter_bootstrap.js',
    'flutter_service_worker.js',
    'main.dart.js',
    'main.dart.wasm',
    'main.dart.mjs',
    'version.json',
    'manifest.json',
    'favicon.png',
    'favicon.ico',
    'assets/AssetManifest.bin',
    'assets/AssetManifest.bin.json',
    'assets/AssetManifest.json',
    'assets/FontManifest.json',
    'assets/NOTICES',
    'canvaskit/canvaskit.js',
    'canvaskit/canvaskit.wasm',
    'canvaskit/chromium/canvaskit.js',
    'canvaskit/chromium/canvaskit.wasm',
    'canvaskit/skwasm.js',
    'canvaskit/skwasm.wasm',
  ];

  static final _refPattern = RegExp(
    r'''(?:src|href)\s*=\s*["']([^"']+)["']'''
    r'''|url\(\s*["']?([^"'\)\s]+)["']?\s*\)'''
    r"""|["']([A-Za-z0-9_./@-]+\.[A-Za-z0-9]{1,8})["']""",
  );
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
