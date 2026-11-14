import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'alarm_scheduler.dart';

class LocalNotificationScheduler implements AlarmScheduler {
  LocalNotificationScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  static const _channelId = 'mini_app_alarms';

  @override
  Future<void> initialize({
    required void Function(String payload) onTap,
  }) async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestSoundPermission: true,
      requestBadgePermission: true,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: android,
        iOS: ios,
        macOS: ios,
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) onTap(payload);
      },
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  @override
  Future<void> schedule({
    required int notificationId,
    required ScheduledAlarm alarm,
    required String payload,
    bool sound = true,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        sound ? _channelId : '${_channelId}_silent',
        sound ? 'Mini app alarms' : 'Mini app alarms (silent)',
        channelDescription: 'Reminders and alarms requested by mini apps',
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: alarm.style == AlarmStyle.alarm,
        playSound: sound,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: sound,
        interruptionLevel: alarm.style == AlarmStyle.alarm
            ? InterruptionLevel.timeSensitive
            : InterruptionLevel.active,
      ),
    );
    await _plugin.zonedSchedule(
      id: notificationId,
      title: alarm.title,
      body: alarm.body,
      scheduledDate: tz.TZDateTime.from(alarm.at.toLocal(), tz.local),
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: payload,
    );
  }

  @override
  Future<void> show({
    required int notificationId,
    required String title,
    String? body,
    required String payload,
    bool sound = true,
  }) {
    // Android keeps a channel's sound once created, so silent notices use
    // their own channel.
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        sound ? _noticeChannelId : _silentChannelId,
        sound ? 'Notifications' : 'Notifications (silent)',
        channelDescription: 'Requests and updates from WorkLane and its apps',
        importance: Importance.high,
        priority: Priority.high,
        playSound: sound,
        enableVibration: sound,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: sound,
      ),
      macOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: sound,
      ),
    );
    return _plugin.show(
      id: notificationId,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  static const _noticeChannelId = 'host_notices';
  static const _silentChannelId = 'host_notices_silent';

  @override
  Future<void> cancel(int notificationId) =>
      _plugin.cancel(id: notificationId);

  @override
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    return details?.notificationResponse?.payload;
  }
}
