import 'dart:convert';

/// Actions the OS call UI (CallKit / ConnectionService) or the mini app
/// reports for a live call.
enum CallAction {
  incoming,
  answered,
  declined,
  ended,
  muted,
  unmuted,
  held,
  unheld,
}

/// One native call, owned by the host and scoped to a mini app.
class CallInfo {
  const CallInfo({
    required this.callId,
    required this.miniAppId,
    required this.callerName,
    this.handle,
    this.hasVideo = false,
    this.route,
    this.payload = const {},
    this.outgoing = false,
  });

  /// Stable id from the mini app's signaling (or the push). Reused across
  /// report / answer / end.
  final String callId;

  /// Catalog id of the VoIP mini app that should join after answer.
  final String miniAppId;

  final String callerName;

  /// Phone number, user id, or other handle shown on the system UI.
  final String? handle;

  final bool hasVideo;

  /// In-mini-app path to open on answer (`/call/42`). Never a URL.
  final String? route;

  /// Opaque signaling for the mini app's WebRTC join (token, SDP, room).
  final Map<String, Object?> payload;

  final bool outgoing;

  Map<String, Object?> toJson() => {
    'callId': callId,
    'miniAppId': miniAppId,
    'callerName': callerName,
    'handle': handle,
    'hasVideo': hasVideo,
    'route': route,
    'payload': payload,
    'outgoing': outgoing,
  };

  factory CallInfo.fromJson(Object? json) {
    final map = Map<String, Object?>.from(json as Map);
    return CallInfo(
      callId: map['callId'] as String? ?? '',
      miniAppId: map['miniAppId'] as String? ?? '',
      callerName: map['callerName'] as String? ?? '',
      handle: map['handle'] as String?,
      hasVideo: map['hasVideo'] == true || map['hasVideo'] == 'true',
      route: map['route'] as String?,
      payload: _map(map['payload']),
      outgoing: map['outgoing'] == true || map['outgoing'] == 'true',
    );
  }

  /// PushKit / FCM data payload. Missing [callId] or [miniAppId] is invalid.
  static CallInfo? fromPush(Map<Object?, Object?> raw) {
    final map = <String, Object?>{
      for (final e in raw.entries) '${e.key}': e.value,
    };
    final callId = map['callId'] as String? ?? '';
    final miniAppId = map['miniAppId'] as String? ?? '';
    if (callId.isEmpty || miniAppId.isEmpty) return null;
    Object? payload = map['payload'];
    if (payload is String && payload.isNotEmpty) {
      payload = _decodeMap(payload);
    }
    return CallInfo(
      callId: callId,
      miniAppId: miniAppId,
      callerName: map['callerName'] as String? ?? miniAppId,
      handle: map['handle'] as String?,
      hasVideo: map['hasVideo'] == true || map['hasVideo'] == 'true',
      route: map['route'] as String?,
      payload: _map(payload),
    );
  }

  CallInfo copyWith({
    String? callerName,
    String? handle,
    bool? hasVideo,
    String? route,
    Map<String, Object?>? payload,
    bool? outgoing,
  }) => CallInfo(
    callId: callId,
    miniAppId: miniAppId,
    callerName: callerName ?? this.callerName,
    handle: handle ?? this.handle,
    hasVideo: hasVideo ?? this.hasVideo,
    route: route ?? this.route,
    payload: payload ?? this.payload,
    outgoing: outgoing ?? this.outgoing,
  );
}

/// Mini-app request to ring the OS. The host fills [CallInfo.miniAppId].
class IncomingCallRequest {
  const IncomingCallRequest({
    required this.callId,
    required this.callerName,
    this.handle,
    this.hasVideo = false,
    this.route,
    this.payload = const {},
    this.outgoing = false,
  });

  final String callId;
  final String callerName;
  final String? handle;
  final bool hasVideo;
  final String? route;
  final Map<String, Object?> payload;
  final bool outgoing;

  Map<String, Object?> toJson() => {
    'callId': callId,
    'callerName': callerName,
    'handle': handle,
    'hasVideo': hasVideo,
    'route': route,
    'payload': payload,
    'outgoing': outgoing,
  };

  factory IncomingCallRequest.fromJson(Object? json) {
    final map = Map<String, Object?>.from(json as Map);
    return IncomingCallRequest(
      callId: map['callId'] as String? ?? '',
      callerName: map['callerName'] as String? ?? '',
      handle: map['handle'] as String?,
      hasVideo: map['hasVideo'] == true,
      route: map['route'] as String?,
      payload: _map(map['payload']),
      outgoing: map['outgoing'] == true,
    );
  }

  CallInfo toCall(String miniAppId) => CallInfo(
    callId: callId,
    miniAppId: miniAppId,
    callerName: callerName,
    handle: handle,
    hasVideo: hasVideo,
    route: route,
    payload: payload,
    outgoing: outgoing,
  );
}

class CallUpdate {
  const CallUpdate({
    required this.callId,
    this.muted,
    this.held,
    this.connected,
  });

  final String callId;
  final bool? muted;
  final bool? held;

  /// The WebRTC session is up; the system in-call UI should show connected.
  final bool? connected;

  Map<String, Object?> toJson() => {
    'callId': callId,
    'muted': muted,
    'held': held,
    'connected': connected,
  };

  factory CallUpdate.fromJson(Object? json) {
    final map = Map<String, Object?>.from(json as Map);
    return CallUpdate(
      callId: map['callId'] as String? ?? '',
      muted: map['muted'] as bool?,
      held: map['held'] as bool?,
      connected: map['connected'] as bool?,
    );
  }
}

Map<String, Object?> _map(Object? json) {
  if (json is Map) {
    return <String, Object?>{for (final e in json.entries) '${e.key}': e.value};
  }
  return const {};
}

Object? _decodeMap(String raw) {
  try {
    return jsonDecode(raw);
  } catch (_) {
    return null;
  }
}
