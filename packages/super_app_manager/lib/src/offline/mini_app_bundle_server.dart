import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:super_app_manager/src/offline/offline_bundle_store.dart';

class BundleResponse {
  const BundleResponse(this.statusCode, this.contentType, this.data);

  final int statusCode;
  final String contentType;
  final Uint8List data;

  bool get isText =>
      contentType.startsWith('text/') ||
      contentType == 'application/javascript' ||
      contentType == 'application/json' ||
      contentType == 'image/svg+xml';
}

/// Serves an installed bundle to a WebView from its own origin.
///
/// iOS uses a custom scheme (`miniapp://<key>/`). Android WebView gives
/// custom schemes an opaque origin, which breaks `fetch` and storage, so
/// there the bundle is served from an intercepted `https://<key>.miniapp.internal/`
/// (`.internal` is reserved for private use and never resolves publicly, so
/// nothing leaks to the network).
class MiniAppBundleServer {
  MiniAppBundleServer(this.bundle, {bool? useHttps})
    : _useHttps = useHttps ?? defaultTargetPlatform == TargetPlatform.android;

  final InstalledBundle bundle;
  final bool _useHttps;

  static const scheme = 'miniapp';
  static const httpsHostSuffix = 'miniapp.internal';

  String get _key => OfflineBundleStore.keyFor(bundle.miniAppId);

  Uri get origin => _useHttps
      ? Uri(scheme: 'https', host: '$_key.$httpsHostSuffix', path: '/')
      : Uri(scheme: scheme, host: _key, path: '/');

  /// `<base href>` from the pack, or `/`. A live publish rewrites that href
  /// to `/mini-apps/live/<id>/` while the files stay at the zip root.
  String get assetPrefix {
    final cached = _assetPrefix;
    if (cached != null) return cached;
    final html = File(p.join(bundle.directory.path, 'index.html'));
    var href = '/';
    if (html.existsSync()) {
      final match = RegExp(
        '<base\\s+href="([^"]*)"',
        caseSensitive: false,
      ).firstMatch(html.readAsStringSync());
      final raw = match?.group(1) ?? '/';
      if (raw.startsWith('/')) {
        href = raw.endsWith('/') ? raw : '$raw/';
      }
    }
    return _assetPrefix = href;
  }

  String? _assetPrefix;

  /// The URL to open: the bundle's index, keeping the query and fragment of
  /// the mini app's remote URL (hash routes, launch parameters).
  Uri startUrl(String remoteUrl) {
    final remote = Uri.tryParse(remoteUrl);
    final prefix = assetPrefix;
    final path = prefix.endsWith('/') ? '${prefix}index.html' : '$prefix/index.html';
    return origin.replace(
      path: path,
      query: remote?.hasQuery == true ? remote!.query : null,
      fragment: remote?.hasFragment == true ? remote!.fragment : null,
    );
  }

  bool handles(Uri url) =>
      url.scheme == origin.scheme && url.host.toLowerCase() == origin.host;

  /// Reads the file for [url]. Paths without an extension that don't exist
  /// fall back to `index.html`, so path-based routes reload correctly.
  Future<BundleResponse> respond(Uri url) async {
    final root = bundle.directory.path;
    final prefix = assetPrefix;
    final requestPath = prefix != '/' && url.path.startsWith(prefix)
        ? url.path.substring(prefix.length)
        : url.path;
    var relative = requestPath.split('/').where((s) => s.isNotEmpty).join('/');
    if (relative.isEmpty || url.path.endsWith('/')) {
      relative = p.url.join(relative, 'index.html');
    }

    final path = OfflineBundleStore.resolveInside(root, relative);
    if (path == null) return BundleResponse(404, 'text/plain', Uint8List(0));
    final file = File(path);
    if (await file.exists()) {
      return BundleResponse(200, mimeType(path), await file.readAsBytes());
    }
    if (p.url.extension(relative).isEmpty) {
      final index = File(p.join(root, 'index.html'));
      if (await index.exists()) {
        return BundleResponse(200, 'text/html', await index.readAsBytes());
      }
    }
    return BundleResponse(404, 'text/plain', Uint8List(0));
  }

  /// Paths of every file in the bundle, relative to its root.
  Future<List<String>> files() async {
    final root = bundle.directory.path;
    return [
      await for (final entity in bundle.directory.list(recursive: true))
        if (entity is File)
          if (p.relative(entity.path, from: root) case final rel
              when !p.split(rel).any((s) => s.startsWith('.')))
            p.split(rel).join('/'),
    ];
  }

  /// For the custom scheme only, injected at document start.
  ///
  /// iOS answers custom-scheme requests with a plain `URLResponse`, so
  /// `fetch` sees status 0 and no headers: `response.ok` is false and
  /// `WebAssembly.instantiateStreaming` rejects the missing `application/wasm`
  /// type, which stops Flutter's engine from loading. This rebuilds
  /// same-origin responses with a real status and `Content-Type`, using the
  /// file list to tell a 404 from an empty file.
  Future<String> customSchemeFetchScript() async {
    final files = jsonEncode(await this.files());
    final types = jsonEncode(_mimeTypes);
    return '''
(() => {
  const files = new Set($files);
  const types = $types;
  const fetch0 = window.fetch.bind(window);
  window.fetch = async (input, init) => {
    const res = await fetch0(input, init);
    if (res.status !== 0) return res;
    let url;
    try {
      url = new URL(res.url || (typeof input === 'string' ? input : input.url), location.href);
    } catch (_) { return res; }
    if (url.protocol !== location.protocol || url.host !== location.host) return res;
    let path = decodeURIComponent(url.pathname).replace(/^\\/+/, '');
    if (path === '' || path.endsWith('/')) path += 'index.html';
    const ext = (path.match(/\\.[^./]+\$/) || [''])[0].toLowerCase();
    const found = files.has(path) || ext === '';
    const type = !found ? 'text/plain' : ext === '' ? 'text/html' : (types[ext] || 'application/octet-stream');
    const out = new Response(found ? await res.arrayBuffer() : null, {
      status: found ? 200 : 404,
      statusText: found ? 'OK' : 'Not Found',
      headers: { 'content-type': type },
    });
    Object.defineProperty(out, 'url', { value: url.href });
    return out;
  };
})();
''';
  }

  static String mimeType(String path) =>
      _mimeTypes[p.extension(path).toLowerCase()] ?? 'application/octet-stream';

  static const _mimeTypes = {
    '.html': 'text/html',
    '.htm': 'text/html',
    '.js': 'application/javascript',
    '.mjs': 'application/javascript',
    '.css': 'text/css',
    '.json': 'application/json',
    '.map': 'application/json',
    '.webmanifest': 'application/manifest+json',
    '.wasm': 'application/wasm',
    '.txt': 'text/plain',
    '.xml': 'application/xml',
    '.png': 'image/png',
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.gif': 'image/gif',
    '.webp': 'image/webp',
    '.avif': 'image/avif',
    '.svg': 'image/svg+xml',
    '.ico': 'image/x-icon',
    '.ttf': 'font/ttf',
    '.otf': 'font/otf',
    '.woff': 'font/woff',
    '.woff2': 'font/woff2',
    '.mp3': 'audio/mpeg',
    '.wav': 'audio/wav',
    '.ogg': 'audio/ogg',
    '.mp4': 'video/mp4',
    '.webm': 'video/webm',
  };
}
