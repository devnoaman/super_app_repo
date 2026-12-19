import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/deep_links/mini_app_deep_link.dart';
import 'package:super_app_manager/src/sounds/super_app_sounds.dart';
import 'package:url_launcher/url_launcher.dart';

import 'alarm_scheduler.dart';
import 'alarm_storage.dart';
import 'local_notification_scheduler_stub.dart'
    if (dart.library.io) 'local_notification_scheduler.dart';
import 'sqlite_alarm_storage.dart';

class AlarmLimits {
  const AlarmLimits({
    this.maxPendingPerMiniApp = 20,
    this.maxIdLength = 128,
    this.maxTitleLength = 120,
    this.maxBodyLength = 500,
  });

  final int maxPendingPerMiniApp;
  final int maxIdLength;
  final int maxTitleLength;
  final int maxBodyLength;
}

/// A tap on a scheduled item whose destination is this mini app (not a URL).
class AlarmTap {
  const AlarmTap({required this.miniAppId, this.route});
  final String miniAppId;
  final String? route;
}

/// Mini apps request alarms; the host schedules them with the OS.
///
/// ```dart
/// await SuperAppAlarms.start(); // in main()
/// SuperAppAlarms.taps.listen((tap) { /* open mini app */ });
/// await SuperAppHost.signOut(user.id); // on logout
/// ```
abstract final class SuperAppAlarms {
  // sqflite has no web database: the web build (dev only) keeps this in memory.
  static AlarmStorage storage = kIsWeb
      ? InMemoryAlarmStorage()
      : SqliteAlarmStorage();
  static AlarmLimits limits = const AlarmLimits();
  static AlarmScheduler scheduler = InMemoryAlarmScheduler();
  static Future<bool> Function(Uri uri) openUrl = (uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static final _taps = StreamController<AlarmTap>.broadcast();
  static Stream<AlarmTap> get taps => _taps.stream;

  static bool _started = false;
  static int _nextNotificationId = 1;

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    if (scheduler is InMemoryAlarmScheduler) {
      scheduler = LocalNotificationScheduler();
    }
    await _hydrateNotificationIds();
    await SuperAppSounds.load();
    await scheduler.initialize(onTap: handlePayload);
    final launched = await scheduler.launchPayload();
    if (launched != null) unawaited(handlePayload(launched));
  }

  @visibleForTesting
  static void debugReset() {
    _started = false;
    scheduler = InMemoryAlarmScheduler();
    storage = InMemoryAlarmStorage();
    clock = DateTime.now;
    _nextNotificationId = 1;
    openUrl = (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<ScheduledAlarm> schedule({
    required String userId,
    required String miniAppId,
    required ScheduleAlarmRequest request,
  }) async {
    if (request.route != null && request.url != null) {
      throw const ShellException(
        ShellErrorCode.failed,
        'Set route or url, not both',
      );
    }
    final route = request.route;
    if (route != null && MiniAppDeepLink.normalizeRoute(route) == null) {
      throw const ShellException(
        ShellErrorCode.failed,
        'route must be a path inside the mini app, not a URL',
      );
    }
    final url = request.url;
    if (url != null && !_urlAllowed(Uri.tryParse(url))) {
      throw ShellException(
        ShellErrorCode.failed,
        'url must be an absolute https URL: $url',
      );
    }
    final title = request.title.trim();
    if (title.isEmpty || title.length > limits.maxTitleLength) {
      throw ShellException(
        ShellErrorCode.failed,
        'Title must be 1-${limits.maxTitleLength} characters',
      );
    }
    final body = request.body;
    if (body != null && body.length > limits.maxBodyLength) {
      throw ShellException(
        ShellErrorCode.failed,
        'Body is longer than ${limits.maxBodyLength} characters',
      );
    }
    final at = request.at.toUtc();
    if (!at.isAfter(clock().toUtc())) {
      throw const ShellException(
        ShellErrorCode.failed,
        'Alarm time must be in the future',
      );
    }
    final id = request.id ?? _newId();
    if (id.isEmpty || id.length > limits.maxIdLength) {
      throw ShellException(
        ShellErrorCode.failed,
        'Alarm id must be 1-${limits.maxIdLength} characters',
      );
    }

    final existing = await storage.get(userId, miniAppId, id);
    if (existing == null &&
        await storage.count(userId, miniAppId) >= limits.maxPendingPerMiniApp) {
      throw ShellException(
        ShellErrorCode.failed,
        'Alarm limit reached (${limits.maxPendingPerMiniApp})',
      );
    }
    if (existing != null) await scheduler.cancel(existing.notificationId);

    final alarm = ScheduledAlarm(
      id: id,
      at: at,
      title: title,
      body: body,
      style: request.style,
      route: route == null ? null : MiniAppDeepLink.normalizeRoute(route),
      url: url,
    );
    final notificationId =
        existing?.notificationId ?? await _freshNotificationId();
    await scheduler.schedule(
      notificationId: notificationId,
      alarm: alarm,
      payload: jsonEncode({
        'miniAppId': miniAppId,
        'route': alarm.route,
        'url': alarm.url,
      }),
      sound: SuperAppSounds.plays(miniAppId),
    );
    await storage.put(
      AlarmRecord(
        userId: userId,
        miniAppId: miniAppId,
        notificationId: notificationId,
        alarm: alarm,
      ),
    );
    return alarm;
  }

  /// Shows a notification now on behalf of [miniAppId] (or the host, when
  /// null), for example a request that needs review. It plays a sound only if
  /// `SuperAppSounds` allows it; a tap opens the mini app at [route] through
  /// [taps].
  static Future<void> notify({
    String? miniAppId,
    required String title,
    String? body,
    String? route,
  }) async {
    await SuperAppSounds.load();
    await scheduler.show(
      notificationId: await _freshNotificationId(),
      title: title,
      body: body,
      payload: jsonEncode({
        'miniAppId': miniAppId,
        'route': route == null ? null : MiniAppDeepLink.normalizeRoute(route),
      }),
      sound: SuperAppSounds.plays(miniAppId),
    );
  }

  /// Cancels OS notifications and deletes matching records. Prefer
  /// [SuperAppHost.signOut] on logout; use this when removing one mini app.
  static Future<int> clear({String? userId, String? miniAppId}) async {
    final records = await storage.list(userId: userId, miniAppId: miniAppId);
    for (final record in records) {
      await scheduler.cancel(record.notificationId);
    }
    return storage.clear(userId: userId, miniAppId: miniAppId);
  }

  static Future<bool> cancel({
    required String userId,
    required String miniAppId,
    required String id,
  }) async {
    final existing = await storage.get(userId, miniAppId, id);
    if (existing == null) return false;
    await scheduler.cancel(existing.notificationId);
    return storage.delete(userId, miniAppId, id);
  }

  static Future<List<ScheduledAlarm>> list({
    required String userId,
    required String miniAppId,
  }) async {
    final now = clock().toUtc();
    final records = await storage.list(userId: userId, miniAppId: miniAppId);
    final pending = <ScheduledAlarm>[];
    for (final record in records) {
      if (record.alarm.at.isAfter(now)) {
        pending.add(record.alarm);
      } else {
        await scheduler.cancel(record.notificationId);
        await storage.delete(userId, miniAppId, record.alarm.id);
      }
    }
    return pending;
  }

  /// OS tap / launch. URL destinations are opened here; mini-app
  /// destinations go to [taps].
  static Future<void> handlePayload(String payload) async {
    Map<String, Object?>? map;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) map = Map<String, Object?>.from(decoded);
    } catch (_) {
      return;
    }
    if (map == null) return;
    final miniAppId = map['miniAppId'] as String?;
    if (miniAppId == null || miniAppId.isEmpty) return;
    final url = map['url'] as String?;
    if (url != null) {
      final uri = Uri.tryParse(url);
      if (_urlAllowed(uri)) {
        await openUrl(uri!);
      }
      return;
    }
    final route = map['route'] as String?;
    _taps.add(
      AlarmTap(
        miniAppId: miniAppId,
        route: MiniAppDeepLink.normalizeRoute(route),
      ),
    );
  }

  static bool _urlAllowed(Uri? uri) {
    if (uri == null || uri.host.isEmpty) return false;
    return uri.scheme == 'https' || (kDebugMode && uri.scheme == 'http');
  }

  static Future<void> _hydrateNotificationIds() async {
    var maxId = 0;
    for (final record in await storage.list()) {
      if (record.notificationId > maxId) maxId = record.notificationId;
    }
    if (_nextNotificationId <= maxId) _nextNotificationId = maxId + 1;
  }

  static Future<int> _freshNotificationId() async {
    await _hydrateNotificationIds();
    return _nextNotificationId++;
  }

  static String _newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(12, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }
}
