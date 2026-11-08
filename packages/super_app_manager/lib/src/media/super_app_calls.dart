import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:super_app_common/super_app_common.dart';

import 'call_platform.dart';
import 'super_app_call_session.dart';

/// Host-native incoming / outgoing calls (CallKit + PushKit on iOS,
/// ConnectionService + full-screen intent on Android).
///
/// Mini apps still run WebRTC in the WebView. The OS call UI lives here so
/// a push can ring the lock screen while Flutter is not running.
///
/// ```dart
/// await SuperAppCalls.start(); // in main(), next to SuperAppAlarms.start()
/// SuperAppCalls.actions.listen((e) { /* open mini app on answered */ });
/// SuperAppCalls.voipTokenChanges.listen((token) { /* upload to gateway */ });
/// ```
///
/// Android FCM (killed process): call [IncomingCallNotifier] from a native
/// `FirebaseMessagingService`, or [handlePush] once Flutter is up.
abstract final class SuperAppCalls {
  static CallsPlatform platform = MethodChannelCallsPlatform();

  static final _actions = StreamController<CallActionEvent>.broadcast();
  static final _tokens = StreamController<String?>.broadcast();

  /// CallKit / ConnectionService actions, including those that arrived
  /// before Flutter was ready.
  static Stream<CallActionEvent> get actions => _actions.stream;

  /// iOS PushKit token. Null on Android / simulator / before permission.
  static Stream<String?> get voipTokenChanges => _tokens.stream;

  static String? voipToken;

  static bool _started = false;
  static CallInfo? _pending;
  static final _active = <String, CallInfo>{};

  /// Bumps whenever the live-call set changes, so a host banner can rebuild.
  static final revision = ValueNotifier<int>(0);

  /// Mini app to open when the ongoing-call notification is tapped.
  static final _returns = StreamController<String>.broadcast();

  static Stream<String> get returns => _returns.stream;

  static List<CallInfo> get current => List.unmodifiable(_active.values);

  static CallInfo? get pending => _pending;

  static CallInfo? pendingFor(String miniAppId) {
    final call = _pending;
    if (call == null || call.miniAppId != miniAppId) return null;
    return call;
  }

  static CallInfo? activeFor(String miniAppId) {
    for (final call in _active.values) {
      if (call.miniAppId == miniAppId) return call;
    }
    return null;
  }

  static CallInfo? byId(String callId) => _active[callId];

  static Future<void> start({String localizedName = 'Super App'}) async {
    if (_started) return;
    _started = true;
    platform.setListener(_onNative);
    await platform.start(localizedName: localizedName);
    voipToken = await platform.voipToken();
    if (voipToken != null) _tokens.add(voipToken);
    final launched = await platform.takePending();
    if (launched != null) {
      _remember(launched);
      _pending = launched;
      SuperAppCallSession.setActive(launched.miniAppId, true);
    }
  }

  /// Android (and tests): a high-priority data message arrived. iOS VoIP
  /// pushes are consumed by PushKit in native code; this is a no-op there
  /// if the same payload already rang CallKit.
  static Future<void> handlePush(Map<String, Object?> payload) =>
      platform.handlePush(payload);

  static Future<void> reportIncoming(CallInfo call) async {
    if (call.callId.isEmpty || _active.containsKey(call.callId)) return;
    _remember(call);
    await platform.reportIncoming(call);
  }

  static Future<void> reportOutgoing(CallInfo call) async {
    final outgoing = call.copyWith(outgoing: true);
    _remember(outgoing);
    SuperAppCallSession.setActive(outgoing.miniAppId, true);
    await platform.reportOutgoing(outgoing);
  }

  static Future<void> endCall(String callId) async {
    final call = _active.remove(callId);
    if (_pending?.callId == callId) _pending = null;
    if (call != null) {
      SuperAppCallSession.setActive(call.miniAppId, false);
    }
    _touch();
    await platform.endCall(callId);
  }

  static Future<void> updateCall(CallUpdate update) =>
      platform.updateCall(update);

  /// Earpiece when [speaker] is false. The next call starts on the earpiece.
  static Future<void> setSpeaker(bool speaker) => platform.setSpeaker(speaker);

  /// Ends every native call for [miniAppId] (or all of them). Used by
  /// `setCallActive(false)` and [SuperAppHost.signOut].
  static Future<void> endAll({String? miniAppId}) async {
    final ids = _active.entries
        .where((e) => miniAppId == null || e.value.miniAppId == miniAppId)
        .map((e) => e.key)
        .toList();
    for (final id in ids) {
      await endCall(id);
    }
    if (miniAppId == null) {
      _pending = null;
      await platform.endAll();
    }
  }

  @visibleForTesting
  static void debugReset() {
    _started = false;
    _pending = null;
    _active.clear();
    voipToken = null;
    platform = InMemoryCallsPlatform();
  }

  static void _onNative(Object method, Object? args) {
    if (method == 'onVoipToken') {
      final token = args is Map ? args['token'] as String? : args as String?;
      voipToken = token;
      _tokens.add(token);
      return;
    }
    if (method == 'onReturnToCall') {
      final id = args is Map ? args['miniAppId'] as String? : null;
      if (id != null && id.isNotEmpty) _returns.add(id);
      return;
    }
    if (method != 'onCallAction' || args is! Map) return;
    final event = CallActionEvent.fromJson(args);
    _apply(event);
    _emit(event);
  }

  static void _apply(CallActionEvent event) {
    final call = event.call;
    switch (event.action) {
      case CallAction.incoming:
        _remember(call);
      case CallAction.answered:
        _remember(call);
        _pending = _active[call.callId] ?? call;
        SuperAppCallSession.setActive(call.miniAppId, true);
      case CallAction.declined:
      case CallAction.ended:
        _active.remove(call.callId);
        if (_pending?.callId == call.callId) _pending = null;
        SuperAppCallSession.setActive(call.miniAppId, false);
        _touch();
      case CallAction.muted:
      case CallAction.unmuted:
      case CallAction.held:
      case CallAction.unheld:
        _remember(call);
    }
  }

  /// Keeps an offer or ICE candidate that arrived before the mini app opened.
  static void note(String callId, {String? sdp, Map<String, Object?>? ice}) {
    final call = _active[callId];
    if (call == null) return;
    final payload = Map<String, Object?>.from(call.payload);
    if (sdp != null && sdp.isNotEmpty) payload['sdp'] = sdp;
    if (ice != null) {
      final existing = payload['ice'];
      final list = existing is List ? List<Object?>.from(existing) : <Object?>[];
      list.add(ice);
      payload['ice'] = list;
    }
    final updated = call.copyWith(payload: payload);
    _active[callId] = updated;
    if (_pending?.callId == callId) _pending = updated;
  }

  static void _remember(CallInfo call) {
    if (call.callId.isEmpty) return;
    final existing = _active[call.callId];
    _active[call.callId] = existing == null
        ? call
        : call.copyWith(payload: _mergePayload(existing.payload, call.payload));
    _touch();
  }

  /// The OS echoes the call it was given at ring time. Offers and ICE noted
  /// after that stay on the call the mini app joins.
  static Map<String, Object?> _mergePayload(
    Map<String, Object?> kept,
    Map<String, Object?> incoming,
  ) {
    final payload = Map<String, Object?>.from(incoming);
    for (final entry in kept.entries) {
      if (entry.key == 'ice') {
        payload['ice'] = _mergeIce(entry.value, payload['ice']);
        continue;
      }
      final next = payload[entry.key];
      if (next == null || (next is String && next.isEmpty)) {
        payload[entry.key] = entry.value;
      }
    }
    return payload;
  }

  static List<Object?> _mergeIce(Object? kept, Object? incoming) {
    final merged = <Object?>[];
    final seen = <String>{};
    void add(Object? value) {
      if (value is! List) return;
      for (final item in value) {
        final candidate = item is Map ? '${item['candidate']}' : '$item';
        if (candidate.isEmpty || !seen.add(candidate)) continue;
        merged.add(item);
      }
    }

    add(kept);
    add(incoming);
    return merged;
  }

  static void _touch() {
    revision.value++;
  }

  static void _emit(CallActionEvent event) {
    _actions.add(event);
  }
}
