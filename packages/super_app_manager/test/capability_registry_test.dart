import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/capabilities/capability_handler.dart';
import 'package:super_app_manager/src/capabilities/capability_registry.dart';
import 'package:super_app_manager/src/capabilities/shell_context.dart';

class _FakeHandler<Req, Res> extends CapabilityHandler<Req, Res> {
  _FakeHandler(this.capability, this.run);

  @override
  final ShellCapability<Req, Res> capability;
  final Future<Res?> Function(Req request) run;

  @override
  Future<Res?> handle(ShellContext ctx, Req request) => run(request);
}

/// Sends [request] through [registry] the way a mini app does (JSON both
/// ways) and decodes the typed result.
Future<Res> _call<Req, Res>(
  CapabilityRegistry registry,
  ShellCapability<Req, Res> capability,
  Req request, {
  Set<String>? granted,
}) async {
  final envelope = jsonDecode(
    jsonEncode(ShellEnvelope.request(capability, request)),
  );
  final response = await registry.dispatch(
    envelope,
    const ShellContext(),
    grantedPermissions: granted,
  );
  return ShellEnvelope.decodeResponse(
    capability,
    jsonDecode(jsonEncode(response)),
  );
}

Matcher _shellError(String code) =>
    throwsA(isA<ShellException>().having((e) => e.code, 'code', code));

void main() {
  test('unknown capability', () async {
    final registry = CapabilityRegistry();
    expect(
      _call(registry, Capabilities.scanQr, null),
      _shellError(ShellErrorCode.unknownCapability),
    );
  });

  test('permission not declared', () async {
    final registry = CapabilityRegistry([
      _FakeHandler(Capabilities.scanQr, (_) async => 'code'),
    ]);
    expect(
      _call(registry, Capabilities.scanQr, null, granted: {'camera'}),
      _shellError(ShellErrorCode.permissionDenied),
    );
    expect(
      await _call(registry, Capabilities.scanQr, null, granted: {'scan'}),
      'code',
    );
  });

  test('null result is cancelled for pickers', () async {
    final registry = CapabilityRegistry([
      _FakeHandler(Capabilities.pickImage, (_) async => null),
    ]);
    expect(
      _call(registry, Capabilities.pickImage, const PickImageRequest()),
      _shellError(ShellErrorCode.cancelled),
    );
  });

  test('void capabilities succeed with no result', () async {
    final registry = CapabilityRegistry([
      _FakeHandler(Capabilities.share, (_) async {}),
    ]);
    await _call(registry, Capabilities.share, const ShareRequest(text: 'hi'));
  });

  test('handler errors become error envelopes', () async {
    final registry = CapabilityRegistry([
      _FakeHandler<void, String>(
        Capabilities.scanQr,
        (_) async => throw StateError('boom'),
      ),
      _FakeHandler<Uri, bool>(
        Capabilities.launchUri,
        (_) async => throw const ShellException(ShellErrorCode.notSupported),
      ),
    ]);
    expect(
      _call(registry, Capabilities.scanQr, null),
      throwsA(
        isA<ShellException>()
            .having((e) => e.code, 'code', ShellErrorCode.failed)
            // Host internals stay in the host's log.
            .having((e) => e.message, 'message', isNot(contains('boom'))),
      ),
    );
    expect(
      _call(registry, Capabilities.launchUri, Uri.parse('https://x.y')),
      _shellError(ShellErrorCode.notSupported),
    );
  });

  test('malformed request', () async {
    final response = await CapabilityRegistry().dispatch(
      'nope',
      const ShellContext(),
    );
    expect(response['ok'], false);
    expect(response['code'], ShellErrorCode.failed);
  });

  group('codec round-trip', () {
    test('pickImage', () async {
      late PickImageRequest seen;
      final registry = CapabilityRegistry([
        _FakeHandler(Capabilities.pickImage, (r) async {
          seen = r;
          return 'b64';
        }),
      ]);
      expect(
        await _call(
          registry,
          Capabilities.pickImage,
          const PickImageRequest(source: ImagePickSource.camera),
        ),
        'b64',
      );
      expect(seen.source, ImagePickSource.camera);
    });

    test('pickLocation', () async {
      final registry = CapabilityRegistry([
        _FakeHandler(
          Capabilities.pickLocation,
          (_) async => const GeoPoint(33.3, 44.4),
        ),
      ]);
      final p = await _call(registry, Capabilities.pickLocation, null);
      expect((p.latitude, p.longitude), (33.3, 44.4));
    });

    test('saveFile', () async {
      late SaveFileRequest seen;
      final registry = CapabilityRegistry([
        _FakeHandler(Capabilities.saveFile, (r) async => seen = r),
      ]);
      await _call(
        registry,
        Capabilities.saveFile,
        SaveFileRequest(
          fileName: 'a.txt',
          bytes: Uint8List.fromList([1, 2, 255]),
        ),
      );
      expect(seen.fileName, 'a.txt');
      expect(seen.bytes, [1, 2, 255]);
    });

    test('share', () async {
      late ShareRequest seen;
      final registry = CapabilityRegistry([
        _FakeHandler(Capabilities.share, (r) async => seen = r),
      ]);
      await _call(
        registry,
        Capabilities.share,
        ShareRequest(
          text: "it's \"quoted\" رثص",
          subject: 's',
          fileName: 'f.bin',
          bytes: Uint8List.fromList([9]),
        ),
      );
      expect(seen.text, "it's \"quoted\" رثص");
      expect(seen.subject, 's');
      expect(seen.bytes, [9]);
    });

    test('scheduleAlarm', () async {
      late ScheduleAlarmRequest seen;
      final registry = CapabilityRegistry([
        _FakeHandler(Capabilities.scheduleAlarm, (r) async {
          seen = r;
          return ScheduledAlarm(
            id: 'a1',
            at: r.at,
            title: r.title,
            url: r.url,
          );
        }),
      ]);
      final at = DateTime.utc(2026, 11, 6, 12);
      final result = await _call(
        registry,
        Capabilities.scheduleAlarm,
        ScheduleAlarmRequest(
          at: at,
          title: 'Stand-up',
          url: 'https://meet.google.com/abc-defg-hij',
        ),
      );
      expect(seen.title, 'Stand-up');
      expect(seen.url, 'https://meet.google.com/abc-defg-hij');
      expect(result.id, 'a1');
    });

    test('launchUri', () async {
      late Uri seen;
      final registry = CapabilityRegistry([
        _FakeHandler(Capabilities.launchUri, (r) async {
          seen = r;
          return true;
        }),
      ]);
      final uri = Uri.parse('https://example.com/a?b=c');
      expect(await _call(registry, Capabilities.launchUri, uri), true);
      expect(seen, uri);
    });

    test('setCallActive', () async {
      late bool seen;
      final registry = CapabilityRegistry([
        _FakeHandler<bool, void>(Capabilities.setCallActive, (r) async {
          seen = r;
        }),
      ]);
      await _call(registry, Capabilities.setCallActive, true);
      expect(seen, isTrue);
    });

    test('reportIncomingCall', () async {
      late IncomingCallRequest seen;
      final registry = CapabilityRegistry([
        _FakeHandler<IncomingCallRequest, void>(
          Capabilities.reportIncomingCall,
          (r) async {
            seen = r;
          },
        ),
      ]);
      await _call(
        registry,
        Capabilities.reportIncomingCall,
        const IncomingCallRequest(
          callId: 'c1',
          callerName: 'Amina',
          payload: {'room': 'r1'},
        ),
      );
      expect(seen.callId, 'c1');
      expect(seen.payload['room'], 'r1');
    });

    test('takePendingCall null', () async {
      final registry = CapabilityRegistry([
        _FakeHandler<void, CallInfo?>(
          Capabilities.takePendingCall,
          (_) async => null,
        ),
      ]);
      expect(await _call(registry, Capabilities.takePendingCall, null), isNull);
    });
  });
}
