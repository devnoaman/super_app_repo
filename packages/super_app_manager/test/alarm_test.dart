import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app(String id, {List<String> permissions = const ['alarm']}) =>
    MiniAppEntity(
      id: id,
      name: id,
      url: 'https://$id.example.com',
      version: '1.0.0',
      requiredVersion: '1.0.0',
      requiredPermissions: permissions,
      apiKey: 'key',
      primaryColor: Colors.teal,
    );

Future<Res> _call<Req, Res>(
  ShellCapability<Req, Res> capability,
  Req request, {
  required MiniAppEntity app,
  String user = 'u1',
}) async {
  final response = await CapabilityRegistry.instance.dispatch(
    jsonDecode(jsonEncode(ShellEnvelope.request(capability, request))),
    ShellContext(
      miniApp: app,
      currentConfig: () => AppConfig(userId: user, apiEndpoint: ''),
    ),
    grantedPermissions: app.requiredPermissions.toSet(),
  );
  return ShellEnvelope.decodeResponse(
    capability,
    jsonDecode(jsonEncode(response)),
  );
}

void main() {
  final events = _app('events');
  late DateTime now;
  late InMemoryAlarmScheduler scheduler;

  setUp(() async {
    SuperAppPermissions.consent = InMemoryPermissionConsentStore();
    for (final user in ['u1', 'u2']) {
      for (final app in ['events', 'shop']) {
        await SuperAppPermissions.consent.grant(user, app, 'alarm');
      }
    }
    SuperAppAlarms.debugReset();
    now = DateTime.utc(2026, 11, 6, 12);
    SuperAppAlarms.clock = () => now;
    scheduler = SuperAppAlarms.scheduler as InMemoryAlarmScheduler;
  });

  tearDown(SuperAppAlarms.debugReset);

  Future<ScheduledAlarm> schedule({
    MiniAppEntity? app,
    String user = 'u1',
    DateTime? at,
    String title = 'Ping',
    String? route,
    String? url,
    String? id,
  }) => _call(
    Capabilities.scheduleAlarm,
    ScheduleAlarmRequest(
      at: at ?? now.add(const Duration(minutes: 5)),
      title: title,
      route: route,
      url: url,
      id: id,
    ),
    app: app ?? events,
    user: user,
  );

  test('needs the alarm permission', () async {
    await expectLater(
      _call(
        Capabilities.listAlarms,
        null,
        app: _app('events', permissions: const []),
      ),
      throwsA(
        isA<ShellException>().having(
          (e) => e.code,
          'code',
          ShellErrorCode.permissionDenied,
        ),
      ),
    );
  });

  test('rejects a time that is not in the future', () async {
    await expectLater(
      schedule(at: now),
      throwsA(isA<ShellException>()),
    );
  });

  test('rejects javascript and hostless urls', () async {
    await expectLater(
      schedule(url: 'javascript:alert(1)'),
      throwsA(isA<ShellException>()),
    );
    await expectLater(
      schedule(url: '/relative'),
      throwsA(isA<ShellException>()),
    );
  });

  test('rejects setting both route and url', () async {
    await expectLater(
      schedule(route: '/profile', url: 'https://meet.google.com/abc'),
      throwsA(isA<ShellException>()),
    );
  });

  test('schedule, list and cancel are scoped by mini app', () async {
    final shop = _app('shop');
    final a = await schedule(id: 'a', route: '/profile');
    await schedule(app: shop, id: 'b', url: 'https://meet.google.com/xyz');
    await schedule(user: 'u2', id: 'c');

    expect(
      (await _call(Capabilities.listAlarms, null, app: events)).single.id,
      a.id,
    );
    expect(
      (await _call(Capabilities.listAlarms, null, app: shop)).single.url,
      'https://meet.google.com/xyz',
    );

    expect(await _call(Capabilities.cancelAlarm, 'b', app: events), isFalse);
    expect(await _call(Capabilities.cancelAlarm, 'a', app: events), isTrue);
    expect(await _call(Capabilities.listAlarms, null, app: events), isEmpty);
    expect(await _call(Capabilities.listAlarms, null, app: shop), hasLength(1));
  });

  test('tap with a route opens that mini app, not a url', () async {
    final taps = <AlarmTap>[];
    final sub = SuperAppAlarms.taps.listen(taps.add);
    await schedule(route: '/profile');
    final payload = scheduler.scheduled.single.payload;
    expect(jsonDecode(payload)['miniAppId'], 'events');
    expect(jsonDecode(payload)['route'], '/profile');
    expect(jsonDecode(payload)['url'], isNull);

    await SuperAppAlarms.handlePayload(payload);
    await pumpEventQueue();
    expect(taps, hasLength(1));
    expect((taps.single.miniAppId, taps.single.route), ('events', '/profile'));
    await sub.cancel();
  });

  test('tap with a url launches it and does not open the mini app', () async {
    final opened = <Uri>[];
    SuperAppAlarms.openUrl = (uri) async {
      opened.add(uri);
      return true;
    };
    final taps = <AlarmTap>[];
    final sub = SuperAppAlarms.taps.listen(taps.add);
    await schedule(url: 'https://meet.google.com/abc-defg-hij');
    await SuperAppAlarms.handlePayload(scheduler.scheduled.single.payload);
    await pumpEventQueue();
    expect(taps, isEmpty);
    expect(opened, [Uri.parse('https://meet.google.com/abc-defg-hij')]);
    await sub.cancel();
  });
}
