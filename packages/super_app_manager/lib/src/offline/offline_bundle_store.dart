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
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
