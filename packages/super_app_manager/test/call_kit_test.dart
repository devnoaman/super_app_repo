import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/media/call_platform.dart';
import 'package:super_app_manager/src/media/super_app_call_session.dart';
import 'package:super_app_manager/src/media/super_app_calls.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app() => MiniAppEntity(
  id: 'events',
  name: 'Events',
  url: 'https://events.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const ['microphone'],
  primaryColor: Colors.teal,
);

IncomingCallRequest _req({String id = 'c1'}) => IncomingCallRequest(
  callId: id,
  callerName: 'Amina',
  handle: '+9647',
  hasVideo: true,
  route: '/call',
  payload: const {'room': 'r1'},
);

Future<Res> _call<Req, Res>(
  ShellCapability<Req, Res> capability,
  Req request, {
  MiniAppEntity? app,
}) async {
  final miniApp = app ?? _app();
  final response = await CapabilityRegistry.instance.dispatch(
    jsonDecode(jsonEncode(ShellEnvelope.request(capability, request))),
    ShellContext(
      miniApp: miniApp,
      currentConfig: () => const AppConfig(userId: 'u1', apiEndpoint: ''),
    ),
    grantedPermissions: miniApp.requiredPermissions.toSet(),
  );
  return ShellEnvelope.decodeResponse(
    capability,
    jsonDecode(jsonEncode(response)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryCallsPlatform native;

  setUp(() async {
    SuperAppCalls.debugReset();
    SuperAppPermissions.consent = InMemoryPermissionConsentStore();
    await SuperAppPermissions.consent.grant('u1', 'events', 'microphone');
    native = SuperAppCalls.platform as InMemoryCallsPlatform;
  });

  tearDown(() async {
    await SuperAppCalls.endAll();
    SuperAppCallSession.clear();
    SuperAppCalls.debugReset();
  });

  test('CallInfo.fromPush requires callId and miniAppId', () {
    expect(CallInfo.fromPush({'callerName': 'A'}), isNull);
    expect(
      CallInfo.fromPush({
        'callId': 'c1',
        'miniAppId': 'events',
        'callerName': 'Amina',
        'hasVideo': 'true',
        'payload': '{"room":"r1"}',
      }),
      isA<CallInfo>()
          .having((c) => c.hasVideo, 'hasVideo', isTrue)
          .having((c) => c.payload['room'], 'room', 'r1'),
    );
  });

  test('reportIncomingCall rings and answer holds the WebView', () async {
    await SuperAppCalls.start();
    final events = <CallAction>[];
    final sub = SuperAppCalls.actions.listen((e) => events.add(e.action));

    await _call(Capabilities.reportIncomingCall, _req());
    expect(native.active.containsKey('c1'), isTrue);
    expect(events, [CallAction.incoming]);

    native.answer('c1');
    await Future<void>.delayed(Duration.zero);
    expect(events, [CallAction.incoming, CallAction.answered]);
    expect(SuperAppCalls.pending?.callId, 'c1');
    expect(SuperAppCallSession.isActive('events'), isTrue);
    expect(
      await _call(Capabilities.takePendingCall, null),
      isA<CallInfo>().having((c) => c.payload['room'], 'room', 'r1'),
    );

    await sub.cancel();
  });

  test('answer keeps the offer stashed before the mini app opens', () async {
    await SuperAppCalls.start();
    await _call(Capabilities.reportIncomingCall, _req());
    SuperAppCalls.note(
      'c1',
      sdp: 'v=0',
      ice: const {'candidate': 'c', 'sdpMid': '0', 'sdpMLineIndex': 0},
    );
    native.answer('c1');
    await Future<void>.delayed(Duration.zero);
    expect(SuperAppCalls.pending?.payload['sdp'], 'v=0');
    expect(SuperAppCalls.pending?.payload['room'], 'r1');
    expect((SuperAppCalls.pending?.payload['ice'] as List).length, 1);

    SuperAppCalls.note(
      'c1',
      ice: const {'candidate': 'd', 'sdpMid': '0', 'sdpMLineIndex': 1},
    );
    final ice = SuperAppCalls.pending?.payload['ice'] as List;
    expect(ice, hasLength(2));
    expect(
      await _call(Capabilities.takePendingCall, null),
      isA<CallInfo>().having((c) => c.payload['sdp'], 'sdp', 'v=0'),
    );
  });

  test('decline does not hold the WebView', () async {
    await SuperAppCalls.start();
    await _call(Capabilities.reportIncomingCall, _req());
    native.decline('c1');
    await Future<void>.delayed(Duration.zero);
    expect(SuperAppCallSession.isActive('events'), isFalse);
    expect(SuperAppCalls.pending, isNull);
  });

  test('setCallActive false ends the native call', () async {
    await SuperAppCalls.start();
    await _call(Capabilities.reportOutgoingCall, _req());
    expect(native.active.containsKey('c1'), isTrue);
    await _call(Capabilities.setCallActive, false);
    expect(native.active.containsKey('c1'), isFalse);
    expect(SuperAppCallSession.isActive('events'), isFalse);
  });

  test('handlePush with a valid payload rings', () async {
    await SuperAppCalls.start();
    await SuperAppCalls.handlePush({
      'callId': 'p1',
      'miniAppId': 'events',
      'callerName': 'Omar',
    });
    expect(native.active.containsKey('p1'), isTrue);
  });

  test('empty callId is rejected', () async {
    expect(
      () => _call(
        Capabilities.reportIncomingCall,
        const IncomingCallRequest(callId: '', callerName: 'A'),
      ),
      throwsA(
        isA<ShellException>().having(
          (e) => e.code,
          'code',
          ShellErrorCode.failed,
        ),
      ),
    );
  });

  test('signOut ends native calls', () async {
    await SuperAppCalls.start();
    await _call(Capabilities.reportIncomingCall, _req());
    native.answer('c1');
    await Future<void>.delayed(Duration.zero);
    expect(SuperAppCallSession.isActive('events'), isTrue);

    await SuperAppCalls.endAll();
    expect(native.active, isEmpty);
    expect(SuperAppCallSession.isActive('events'), isFalse);
  });
}
