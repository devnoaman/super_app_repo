import 'alarm_scheduler.dart';
import 'package:super_app_common/super_app_common.dart';

/// Web / tests: no OS notifications. [SuperAppAlarms.start] still swaps
/// an [InMemoryAlarmScheduler] for this type so the API is the same.
class LocalNotificationScheduler implements AlarmScheduler {
  @override
  Future<void> initialize({
    required void Function(String payload) onTap,
  }) async {}

  @override
  Future<void> schedule({
    required int notificationId,
    required ScheduledAlarm alarm,
    required String payload,
    bool sound = true,
  }) async {}

  @override
  Future<void> show({
    required int notificationId,
    required String title,
    String? body,
    required String payload,
    bool sound = true,
  }) async {}

  @override
  Future<void> cancel(int notificationId) async {}

  @override
  Future<String?> launchPayload() async => null;
}
