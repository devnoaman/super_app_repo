import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/keep_alive/super_app_keep_alive.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app() => MiniAppEntity(
  id: 'events',
  name: 'Events',
  url: 'https://events.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const ['auth', 'alarm', 'drafts', 'outbox'],
  primaryColor: Colors.teal,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MiniAppEntity app;
  late InMemoryAlarmScheduler scheduler;

  setUp(() {
    app = _app();
    SuperAppAuth.consent = InMemoryAuthConsentStore();
    SuperAppPermissions.consent = InMemoryPermissionConsentStore();
    SuperAppDrafts.storage = InMemoryDraftStorage();
    SuperAppOutbox.storage = InMemoryOutboxStorage();
    SuperAppAlarms.debugReset();
    SuperAppCalls.debugReset();
    SuperAppAuth.clearTokens();
    SuperAppKeepAlive.duration = const Duration(minutes: 3);
    SuperAppKeepAlive.maxEntries = 3;
    scheduler = SuperAppAlarms.scheduler as InMemoryAlarmScheduler;
  });

  tearDown(() async {
    SuperAppAlarms.debugReset();
    SuperAppAuth.clearTokens();
    await SuperAppKeepAlive.clear();
  });

  MiniAppAuthGrant grant(String userId) => MiniAppAuthGrant(
    miniApp: app,
    userId: userId,
    scopes: const ['profile'],
  );

  AccessToken token(String value) => AccessToken(
    token: value,
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
    scopes: const ['profile'],
  );

  Future<void> seed(String userId) async {
    SuperAppAuth.cacheToken(grant(userId), token('$userId-token'));
    await SuperAppAuth.consent.grant(userId, app.id, const ['profile']);
    await SuperAppPermissions.consent.grant(userId, app.id, 'camera');
    await SuperAppDrafts.storage.put(
      DraftScope(userId: userId, miniAppId: app.id),
      Draft(
        service: 'booking',
        id: userId,
        updatedAt: DateTime(2026, 1, 1),
        data: const {'n': 1},
      ),
    );
    await SuperAppOutbox.storage.put(
      OutboxEntry(
        userId: userId,
        miniAppId: app.id,
        headers: const {},
        maxAttempts: 3,
        item: OutboxItem(
          id: userId,
          method: 'POST',
          url: 'https://events.example.com/q',
          status: OutboxStatus.pending,
          attempts: 0,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      ),
    );
    SuperAppAlarms.clock = () => DateTime.utc(2026, 11, 6, 12);
    await SuperAppAlarms.schedule(
      userId: userId,
      miniAppId: app.id,
      request: ScheduleAlarmRequest(
        id: userId,
        at: DateTime.utc(2026, 11, 6, 13),
        title: 'Ping $userId',
      ),
    );
  }

  test('signOut drops one user and leaves the other', () async {
    await seed('u1');
    await seed('u2');
    KeepAliveRegistry.park(
      ParkedMiniApp(
        miniApp: app,
        userId: 'u1',
        keepAlive: InAppWebViewKeepAlive(),
        bundleServer: null,
      ),
    );
    SuperAppCallSession.setActive(app.id, true);

    expect(SuperAppKeepAlive.isParked(app.id), isTrue);
    expect(SuperAppCallSession.isActive(app.id), isTrue);
    expect(SuperAppAuth.cachedToken(grant('u1'))?.token, 'u1-token');
    expect(await SuperAppAuth.consent.granted('u1', app.id), isNotEmpty);
    expect(
      await SuperAppPermissions.consent.granted('u1', app.id, 'camera'),
      isTrue,
    );

    await SuperAppHost.signOut('u1');

    expect(SuperAppKeepAlive.isParked(app.id), isFalse);
    expect(SuperAppCallSession.isActive(app.id), isFalse);
    expect(SuperAppAuth.cachedToken(grant('u1')), isNull);
    expect(await SuperAppAuth.consent.granted('u1', app.id), isEmpty);
    expect(
      await SuperAppPermissions.consent.granted('u1', app.id, 'camera'),
      isFalse,
    );
    expect(
      await SuperAppDrafts.storage.list(
        const DraftScope(userId: 'u1', miniAppId: 'events'),
      ),
      isEmpty,
    );
    expect(await SuperAppOutbox.storage.list(userId: 'u1'), isEmpty);
    expect(await SuperAppAlarms.storage.list(userId: 'u1'), isEmpty);
    expect(scheduler.scheduled, hasLength(1));
    expect(scheduler.scheduled.single.alarm.id, 'u2');

    expect(SuperAppAuth.cachedToken(grant('u2'))?.token, 'u2-token');
    expect(await SuperAppAuth.consent.granted('u2', app.id), isNotEmpty);
    expect(
      await SuperAppPermissions.consent.granted('u2', app.id, 'camera'),
      isTrue,
    );
    expect(
      await SuperAppDrafts.storage.list(
        const DraftScope(userId: 'u2', miniAppId: 'events'),
      ),
      hasLength(1),
    );
    expect(await SuperAppOutbox.storage.list(userId: 'u2'), hasLength(1));
    expect(await SuperAppAlarms.storage.list(userId: 'u2'), hasLength(1));
  });
}
