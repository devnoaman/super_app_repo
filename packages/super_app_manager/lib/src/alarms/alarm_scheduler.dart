import 'package:super_app_common/super_app_common.dart';

/// OS (or test) backend that actually fires [ScheduledAlarm]s.
abstract class AlarmScheduler {
  Future<void> initialize({required void Function(String payload) onTap});

  /// [sound] false delivers it silently (see `SuperAppSounds`).
  Future<void> schedule({
    required int notificationId,
    required ScheduledAlarm alarm,
    required String payload,
    bool sound = true,
  });

  /// Shows a notification now, also while the app is in front.
  Future<void> show({
    required int notificationId,
    required String title,
    String? body,
    required String payload,
    bool sound = true,
  });

  Future<void> cancel(int notificationId);

  /// Payload that launched the app from a notification, if any.
  Future<String?> launchPayload();
}

/// Records schedules without talking to the OS. Used in tests, and until
/// [SuperAppAlarms.start] swaps in the plugin scheduler.
class InMemoryAlarmScheduler implements AlarmScheduler {
  final scheduled = <({int id, ScheduledAlarm alarm, String payload})>[];
  final shown = <({int id, String title, String? body, String payload, bool sound})>[];
  final silent = <int>{};
  void Function(String payload)? onTap;
  String? launchedWith;

  @override
  Future<void> initialize({
    required void Function(String payload) onTap,
  }) async {
    this.onTap = onTap;
  }

  @override
  Future<void> schedule({
    required int notificationId,
    required ScheduledAlarm alarm,
    required String payload,
    bool sound = true,
  }) async {
    scheduled.removeWhere((s) => s.id == notificationId);
    scheduled.add((id: notificationId, alarm: alarm, payload: payload));
    if (sound) {
      silent.remove(notificationId);
    } else {
      silent.add(notificationId);
    }
  }

  @override
  Future<void> show({
    required int notificationId,
    required String title,
    String? body,
    required String payload,
    bool sound = true,
  }) async {
    shown.add((id: notificationId, title: title, body: body, payload: payload, sound: sound));
  }

  @override
  Future<void> cancel(int notificationId) async {
    scheduled.removeWhere((s) => s.id == notificationId);
  }

  @override
  Future<String?> launchPayload() async => launchedWith;

  void fire(String payload) => onTap?.call(payload);
}
