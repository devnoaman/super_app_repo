import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:super_app_common/super_app_common.dart';

/// Native CallKit / PushKit / ConnectionService.
abstract class CallsPlatform {
  Future<void> start({required String localizedName});

  Future<void> reportIncoming(CallInfo call);

  Future<void> reportOutgoing(CallInfo call);

  Future<void> endCall(String callId);

  Future<void> updateCall(CallUpdate update);

  Future<void> setSpeaker(bool speaker);

  Future<String?> voipToken();

  Future<CallInfo?> takePending();

  Future<void> handlePush(Map<String, Object?> payload);

  Future<void> endAll();

  void setListener(void Function(Object method, Object? args)? listener);
}

/// MethodChannel to this plugin's Android / iOS CallKit implementation.
class MethodChannelCallsPlatform implements CallsPlatform {
  MethodChannelCallsPlatform({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'super_app_manager/calls';
  final MethodChannel _channel;

  @override
  void setListener(void Function(Object method, Object? args)? listener) {
    if (listener == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      listener(call.method, call.arguments);
    });
  }

  @override
  Future<void> start({required String localizedName}) => _invoke('start', {
    'localizedName': localizedName,
  });

  @override
  Future<void> reportIncoming(CallInfo call) =>
      _invoke('reportIncoming', call.toJson());

  @override
  Future<void> reportOutgoing(CallInfo call) =>
      _invoke('reportOutgoing', call.toJson());

  @override
  Future<void> endCall(String callId) => _invoke('endCall', {'callId': callId});

  @override
  Future<void> updateCall(CallUpdate update) =>
      _invoke('updateCall', update.toJson());

  @override
  Future<void> setSpeaker(bool speaker) =>
      _invoke('setSpeaker', {'speaker': speaker});

  @override
  Future<String?> voipToken() async {
    try {
      return await _channel.invokeMethod<String>('voipToken');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<CallInfo?> takePending() async {
    try {
      final raw = await _channel.invokeMethod<Object>('takePending');
      if (raw is Map) return CallInfo.fromJson(raw);
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> handlePush(Map<String, Object?> payload) =>
      _invoke('handlePush', payload);

  @override
  Future<void> endAll() => _invoke('endAll');

  Future<void> _invoke(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // macOS / tests without a plugin: ringing is host-native only.
    } on PlatformException catch (e) {
      throw ShellException(ShellErrorCode.failed, e.message ?? method);
    }
  }
}

/// In-memory stand-in for unit tests. Does not ring the OS.
class InMemoryCallsPlatform implements CallsPlatform {
  final active = <String, CallInfo>{};
  CallInfo? pending;
  String? token;
  void Function(Object method, Object? args)? listener;

  @override
  void setListener(void Function(Object method, Object? args)? listener) {
    this.listener = listener;
  }

  @override
  Future<void> start({required String localizedName}) async {}

  @override
  Future<void> reportIncoming(CallInfo call) async {
    active[call.callId] = call;
    listener?.call(
      'onCallAction',
      CallActionEvent(CallAction.incoming, call).toJson(),
    );
  }

  @override
  Future<void> reportOutgoing(CallInfo call) async {
    active[call.callId] = call.copyWith(outgoing: true);
  }

  @override
  Future<void> endCall(String callId) async {
    final call = active.remove(callId);
    if (pending?.callId == callId) pending = null;
    if (call == null) return;
    listener?.call(
      'onCallAction',
      CallActionEvent(CallAction.ended, call).toJson(),
    );
  }

  @override
  Future<void> updateCall(CallUpdate update) async {}

  @override
  Future<void> setSpeaker(bool speaker) async {}

  @override
  Future<String?> voipToken() async => token;

  @override
  Future<CallInfo?> takePending() async {
    final call = pending;
    pending = null;
    return call;
  }

  @override
  Future<void> handlePush(Map<String, Object?> payload) async {
    final call = CallInfo.fromPush(payload);
    if (call == null) return;
    await reportIncoming(call);
  }

  @override
  Future<void> endAll() async {
    final ids = active.keys.toList();
    for (final id in ids) {
      await endCall(id);
    }
  }

  /// Tests: user accepted the lock-screen call.
  void answer(String callId) {
    final call = active[callId];
    if (call == null) return;
    pending = call;
    listener?.call(
      'onCallAction',
      CallActionEvent(CallAction.answered, call).toJson(),
    );
  }

  /// Tests: user dismissed the lock-screen call.
  void decline(String callId) {
    final call = active.remove(callId);
    if (call == null) return;
    listener?.call(
      'onCallAction',
      CallActionEvent(CallAction.declined, call).toJson(),
    );
  }
}
