/// How the host presents the scheduled item when [ScheduleAlarmRequest.at]
/// arrives.
enum AlarmStyle {
  /// A banner / notification. Tapping it follows [ScheduleAlarmRequest.route]
  /// or [ScheduleAlarmRequest.url].
  notification,

  /// A full-screen alarm on Android (`fullScreenIntent`). On iOS this is a
  /// time-sensitive notification (critical alerts need an Apple entitlement).
  alarm,
}

/// Ask the host to fire a notification or alarm at [at].
///
/// Set at most one of [route] and [url]. Neither opens the mini app's start
/// page. Both is an error.
class ScheduleAlarmRequest {
  const ScheduleAlarmRequest({
    required this.at,
    required this.title,
    this.body,
    this.style = AlarmStyle.notification,
    this.id,
    this.route,
    this.url,
  });

  /// When it should fire. Stored and sent as UTC.
  final DateTime at;
  final String title;
  final String? body;
  final AlarmStyle style;

  /// Reusing the id of a pending item replaces it.
  final String? id;

  /// In-mini-app path (`/meeting/42`). Never a URL.
  final String? route;

  /// `http`/`https` destination for tap (meeting link). Other schemes are
  /// rejected.
  final String? url;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'title': title,
    'body': body,
    'style': style.name,
    'id': id,
    'route': route,
    'url': url,
  };

  factory ScheduleAlarmRequest.fromJson(Object? json) {
    final map = json as Map;
    return ScheduleAlarmRequest(
      at: DateTime.parse(map['at'] as String).toUtc(),
      title: map['title'] as String,
      body: map['body'] as String?,
      style:
          AlarmStyle.values.asNameMap()[map['style'] as String?] ??
          AlarmStyle.notification,
      id: map['id'] as String?,
      route: map['route'] as String?,
      url: map['url'] as String?,
    );
  }
}

class ScheduledAlarm {
  const ScheduledAlarm({
    required this.id,
    required this.at,
    required this.title,
    this.body,
    this.style = AlarmStyle.notification,
    this.route,
    this.url,
  });

  final String id;
  final DateTime at;
  final String title;
  final String? body;
  final AlarmStyle style;
  final String? route;
  final String? url;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'title': title,
    'body': body,
    'style': style.name,
    'route': route,
    'url': url,
  };

  factory ScheduledAlarm.fromJson(Object? json) {
    final map = json as Map;
    return ScheduledAlarm(
      id: map['id'] as String,
      at: DateTime.parse(map['at'] as String).toUtc(),
      title: map['title'] as String,
      body: map['body'] as String?,
      style:
          AlarmStyle.values.asNameMap()[map['style'] as String?] ??
          AlarmStyle.notification,
      route: map['route'] as String?,
      url: map['url'] as String?,
    );
  }
}
