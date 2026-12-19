import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';
import 'package:super_app_manager/src/offline/super_app_connectivity.dart';

import 'outbox_storage.dart';
import 'sqlite_outbox_storage.dart';

class OutboxLimits {
  const OutboxLimits({
    this.maxBodyBytes = 1024 * 1024,
    this.maxPendingPerMiniApp = 500,
    this.maxAttempts = 8,
    this.keepFinishedFor = const Duration(days: 7),
    this.requestTimeout = const Duration(seconds: 30),
    this.maxResponseBodyChars = 16 * 1024,
    this.maxIdLength = 128,
  });

  final int maxBodyBytes;
  final int maxPendingPerMiniApp;

  /// Default when the request doesn't set one; requests can't exceed it.
  final int maxAttempts;

  /// Sent and failed items are deleted this long after they finished.
  final Duration keepFinishedFor;
  final Duration requestTimeout;
  final int maxResponseBodyChars;
  final int maxIdLength;
}

/// Decides which URLs a mini app may queue requests to.
typedef OutboxUrlPolicy = bool Function(MiniAppEntity? miniApp, Uri url);

/// Fresh request headers applied when a queued item is sent.
///
/// A mini-app token lasts minutes, so the host replaces `Authorization`
/// here instead of storing one with the queued request.
typedef OutboxAuthorizer = Future<Map<String, String>> Function({
  required String userId,
  required String miniAppId,
});

/// A sent or failed item, for the host to forward to the open mini app.
class OutboxChange {
  const OutboxChange(this.userId, this.miniAppId, this.item);
  final String userId;
  final String miniAppId;
  final OutboxItem item;
}

/// Sends requests mini apps queued while offline (or that failed), from the
/// host, so they go out even after the mini app was closed.
///
/// ```dart
/// SuperAppOutbox.start(); // in main(): replays what's left from last run
/// SuperAppOutbox.allowUrl = (app, url) =>
///     SuperAppOutbox.sameHostAsMiniApp(app, url) || url.host == 'api.example.com';
/// await SuperAppHost.signOut(user.id); // on logout
/// ```
///
/// Requests go out while the app is running; a request queued just before
/// the app is killed is sent on the next launch.
abstract final class SuperAppOutbox {
  // sqflite has no web database: the web build (dev only) keeps this in memory.
  static OutboxStorage storage = kIsWeb
      ? InMemoryOutboxStorage()
      : SqliteOutboxStorage();
  static OutboxLimits limits = const OutboxLimits();
  static OutboxUrlPolicy allowUrl = sameHostAsMiniApp;
  static OutboxAuthorizer? authorizer;
  static http.Client Function() clientFactory = http.Client.new;

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static final _changes = StreamController<OutboxChange>.broadcast();
  static Stream<OutboxChange> get changes => _changes.stream;

  /// The mini app's own host or its subdomains. Standalone mini apps (no
  /// host entity) may use any host.
  static bool sameHostAsMiniApp(MiniAppEntity? miniApp, Uri url) {
    if (miniApp == null) return true;
    final appHost = Uri.tryParse(miniApp.url)?.host.toLowerCase() ?? '';
    final host = url.host.toLowerCase();
    return appHost.isNotEmpty &&
        (host == appHost || host.endsWith('.$appHost'));
  }

  static bool _started = false;
  static bool _listening = false;
  static Timer? _timer;
  static Future<void> _queue = Future.value();
  static final Map<String, MiniAppEntity> _apps = {};
  static const _maxRedirects = 5;
  static const _redirectStatus = {301, 302, 303, 307, 308};

  /// Replays pending requests now and whenever the device reconnects.
  static void start() {
    if (_started) return;
    _started = true;
    if (!_listening) {
      _listening = true;
      SuperAppConnectivity.isOnline.addListener(() {
        if (_started && SuperAppConnectivity.isOnline.value) flush();
      });
    }
    flush();
  }

  @visibleForTesting
  static void debugReset() {
    _started = false;
    _timer?.cancel();
    _timer = null;
    _queue = Future.value();
    _apps.clear();
    authorizer = null;
  }

  static bool _schemeAllowed(Uri uri) =>
      uri.scheme == 'https' || (kDebugMode && uri.scheme == 'http');

  /// Same rules as enqueue: https (http in debug) and [allowUrl].
  static bool _destinationAllowed(MiniAppEntity? miniApp, Uri uri) =>
      uri.host.isNotEmpty && _schemeAllowed(uri) && allowUrl(miniApp, uri);

  /// Scheme, host and port. [Uri.port] fills in 80/443 when omitted, so
  /// `https://h` and `https://h:443` match, but `https://h:8443` does not.
  static bool _sameOrigin(Uri a, Uri b) =>
      a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
      a.host.toLowerCase() == b.host.toLowerCase() &&
      a.port == b.port;

  static const _methods = {'POST', 'PUT', 'PATCH', 'DELETE', 'GET'};

  static Future<OutboxItem> enqueue({
    required String userId,
    required String miniAppId,
    required OutboxRequest request,
    MiniAppEntity? miniApp,
  }) async {
    final uri = Uri.tryParse(request.url);
    if (uri == null || uri.host.isEmpty || !_schemeAllowed(uri)) {
      throw ShellException(
        ShellErrorCode.failed,
        'Outbox URLs must be absolute https URLs: ${request.url}',
      );
    }
    if (!allowUrl(miniApp, uri)) {
      throw ShellException(
        ShellErrorCode.permissionDenied,
        'This mini app may not queue requests to ${uri.host}',
      );
    }
    if (miniApp != null) _apps[miniAppId] = miniApp;
    final method = request.method.toUpperCase();
    if (!_methods.contains(method)) {
      throw ShellException(
        ShellErrorCode.failed,
        'Unsupported method $method',
      );
    }
    final size = request.body == null ? 0 : utf8.encode(request.body!).length;
    if (size > limits.maxBodyBytes) {
      throw ShellException(
        ShellErrorCode.failed,
        'Body is $size bytes; the limit is ${limits.maxBodyBytes}',
      );
    }
    final id = request.id ?? _newId();
    if (id.isEmpty || id.length > limits.maxIdLength) {
      throw ShellException(
        ShellErrorCode.failed,
        'Outbox id must be 1-${limits.maxIdLength} characters',
      );
    }
    final replacing = await storage.get(userId, miniAppId, id) != null;
    if (!replacing &&
        await storage.countPending(userId, miniAppId) >=
            limits.maxPendingPerMiniApp) {
      throw ShellException(
        ShellErrorCode.failed,
        'Outbox is full (${limits.maxPendingPerMiniApp} pending requests)',
      );
    }

    final headers = Map<String, String>.of(request.headers);
    if (!headers.keys.any((k) => k.toLowerCase() == 'idempotency-key')) {
      headers['Idempotency-Key'] = id;
    }
    final now = clock();
    final item = OutboxItem(
      id: id,
      service: request.service,
      method: method,
      url: uri.toString(),
      status: OutboxStatus.pending,
      attempts: 0,
      createdAt: now,
      updatedAt: now,
      nextAttemptAt: now,
    );
    await storage.put(
      OutboxEntry(
        userId: userId,
        miniAppId: miniAppId,
        item: item,
        headers: headers,
        body: request.body,
        maxAttempts: min(
          request.maxAttempts ?? limits.maxAttempts,
          limits.maxAttempts,
        ).clamp(1, limits.maxAttempts),
      ),
    );
    start();
    unawaited(flush());
    return item;
  }

  /// Sends due requests; [force] ignores backoff (and the offline check).
  /// Calls run one after another.
  static Future<void> flush({bool force = false}) =>
      _queue = _queue.then((_) => _flush(force)).catchError((Object e) {
        debugPrint('SuperAppOutbox: flush failed: $e');
      });

  static Future<void> _flush(bool force) async {
    if (!force && !SuperAppConnectivity.isOnline.value) return;
    _timer?.cancel();

    final expired = clock().subtract(limits.keepFinishedFor);
    for (final status in [OutboxStatus.sent, OutboxStatus.failed]) {
      await storage.clear(status: status, updatedBefore: expired);
    }

    final pending = await storage.list(status: OutboxStatus.pending);
    if (pending.isEmpty) return;

    // Within a service, a request waits until the ones queued before it
    // are sent, so the server sees them in order.
    final blocked = <(String, String, String)>{};
    DateTime? earliest;
    void defer(OutboxEntry e, DateTime at) {
      final service = e.item.service;
      if (service != null) blocked.add((e.userId, e.miniAppId, service));
      if (earliest == null || at.isBefore(earliest!)) earliest = at;
    }

    final client = clientFactory();
    try {
      for (final entry in pending) {
        final service = entry.item.service;
        if (service != null &&
            blocked.contains((entry.userId, entry.miniAppId, service))) {
          continue;
        }
        final next = entry.item.nextAttemptAt;
        if (!force && next != null && next.isAfter(clock())) {
          defer(entry, next);
          continue;
        }

        final result = await _send(client, entry);
        final current = await storage.get(
          entry.userId,
          entry.miniAppId,
          entry.item.id,
        );
        // Removed or replaced by the mini app while sending.
        if (current == null || current.item.createdAt != entry.item.createdAt) {
          continue;
        }
        await storage.put(entry.withItem(result));
        if (result.status == OutboxStatus.pending) {
          defer(entry, result.nextAttemptAt!);
        } else {
          _changes.add(OutboxChange(entry.userId, entry.miniAppId, result));
        }
      }
    } finally {
      client.close();
    }

    final at = earliest;
    if (at != null) {
      final wait = at.difference(clock());
      _timer = Timer(
        wait < const Duration(seconds: 1) ? const Duration(seconds: 1) : wait,
        flush,
      );
    }
  }

  static Future<OutboxItem> _send(http.Client client, OutboxEntry entry) async {
    final attempts = entry.item.attempts + 1;
    try {
      final response = await _exchange(client, entry);
      final status = response.statusCode;
      final responseBody = response.body.length > limits.maxResponseBodyChars
          ? response.body.substring(0, limits.maxResponseBodyChars)
          : response.body;
      if (status >= 200 && status < 300) {
        return entry.item.update(
          status: OutboxStatus.sent,
          updatedAt: clock(),
          attempts: attempts,
          responseStatus: status,
          responseBody: responseBody,
        );
      }
      if (status >= 300 && status < 400) {
        final location = response.headers['location'];
        return entry.item.update(
          status: OutboxStatus.failed,
          updatedAt: clock(),
          attempts: attempts,
          lastError:
              'HTTP $status redirect refused'
              '${location == null ? '' : ' (to $location)'}',
          responseStatus: status,
        );
      }
      final retryable = status == 408 || status == 429 || status >= 500;
      if (!retryable) {
        return entry.item.update(
          status: OutboxStatus.failed,
          updatedAt: clock(),
          attempts: attempts,
          lastError: 'HTTP $status',
          responseStatus: status,
          responseBody: responseBody,
        );
      }
      final retryAfter = int.tryParse(response.headers['retry-after'] ?? '');
      return _retry(
        entry,
        attempts,
        'HTTP $status',
        status: status,
        after: retryAfter == null ? null : Duration(seconds: retryAfter),
      );
    } on _RedirectRefused catch (e) {
      return entry.item.update(
        status: OutboxStatus.failed,
        updatedAt: clock(),
        attempts: attempts,
        lastError: e.toString(),
        responseStatus: e.status,
      );
    } catch (e) {
      return _retry(entry, attempts, '$e');
    }
  }

  /// Sends [entry], following redirects only after [allowUrl] and the
  /// https/debug-http rules accept the next URL. The client's own redirect
  /// following is off, so a disallowed Location is never requested.
  static Future<http.Response> _exchange(
    http.Client client,
    OutboxEntry entry,
  ) async {
    var method = entry.item.method;
    var url = Uri.parse(entry.item.url);
    var headers = Map<String, String>.of(entry.headers);
    var body = entry.body;
    final fresh = await authorizer?.call(
      userId: entry.userId,
      miniAppId: entry.miniAppId,
    );
    if (fresh != null) headers.addAll(fresh);
    final app = _policyApp(entry);

    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final request = http.Request(method, url)
        ..followRedirects = false
        ..headers.addAll(headers);
      if (body != null) request.body = body;
      final response = await http.Response.fromStream(
        await client.send(request),
      ).timeout(limits.requestTimeout);

      final status = response.statusCode;
      if (!_redirectStatus.contains(status)) return response;
      if (hop == _maxRedirects) {
        throw _RedirectRefused(status, response.headers['location']);
      }

      final location = response.headers['location'];
      if (location == null || location.isEmpty) {
        throw _RedirectRefused(status, null, reason: 'no Location');
      }
      final next = url.resolve(location);
      if (!_destinationAllowed(app, next)) {
        throw _RedirectRefused(status, next.toString());
      }

      if (status == 301 || status == 302 || status == 303) {
        method = 'GET';
        body = null;
        headers.removeWhere((name, _) {
          final n = name.toLowerCase();
          return n == 'content-type' ||
              n == 'content-length' ||
              n == 'transfer-encoding';
        });
      }
      if (!_sameOrigin(url, next)) {
        headers.removeWhere((name, _) {
          final n = name.toLowerCase();
          return n == 'authorization' || n == 'cookie' || n == 'cookie2';
        });
      }
      url = next;
    }
    throw const _RedirectRefused(0, null, reason: 'too many redirects');
  }

  /// Catalog entry from enqueue, or a stub whose url is the queued origin so
  /// a process restart cannot fall through to `allowUrl(null, …)` (the
  /// default policy treats null as "any host").
  static MiniAppEntity? _policyApp(OutboxEntry entry) {
    final cached = _apps[entry.miniAppId];
    if (cached != null) return cached;
    final queued = Uri.tryParse(entry.item.url);
    if (queued == null || queued.host.isEmpty) return null;
    return MiniAppEntity(
      id: entry.miniAppId,
      name: entry.miniAppId,
      url: queued.origin,
      version: '0',
      requiredVersion: '0',
      requiredPermissions: const [],
      primaryColor: const Color(0x00000000),
    );
  }

  static final _random = Random();

  static OutboxItem _retry(
    OutboxEntry entry,
    int attempts,
    String error, {
    int? status,
    Duration? after,
  }) {
    final now = clock();
    if (attempts >= entry.maxAttempts) {
      return entry.item.update(
        status: OutboxStatus.failed,
        updatedAt: now,
        attempts: attempts,
        lastError: error,
        responseStatus: status,
      );
    }
    final backoff = Duration(
      milliseconds: min(
        5000 * pow(2, attempts - 1).toInt(),
        const Duration(hours: 1).inMilliseconds,
      ),
    );
    final jitter = 0.8 + _random.nextDouble() * 0.4;
    final delay = after ?? backoff * jitter;
    return entry.item.update(
      status: OutboxStatus.pending,
      updatedAt: now,
      attempts: attempts,
      nextAttemptAt: now.add(delay),
      lastError: error,
      responseStatus: status,
    );
  }

  static String _newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(12, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }
}

class _RedirectRefused implements Exception {
  const _RedirectRefused(this.status, this.location, {this.reason});

  final int status;
  final String? location;
  final String? reason;

  @override
  String toString() {
    if (reason != null && location == null) {
      return 'HTTP $status redirect refused ($reason)';
    }
    return 'HTTP $status redirect refused'
        '${location == null ? '' : ' (to $location)'}';
  }
}
