import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/src/presentation/mini_app_permission_access.dart';
import 'package:super_app_manager/super_app_manager.dart';

void main() {
  final app = MiniAppEntity(
    id: 'events',
    name: 'Events',
    url: 'https://events.example.com',
    version: '1.0.0',
    requiredVersion: '1.0.0',
    requiredPermissions: ['auth'],
    authScopes: ['profile', 'phone'],
    primaryColor: Colors.teal,
  );

  setUp(() => SuperAppAuth.consent = InMemoryAuthConsentStore());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: MiniAppPermissionAccess(miniApp: app, userId: 'u1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool value(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch)).value;

  testWidgets('sign-in is off before the user allowed anything', (t) async {
    await pump(t);
    expect(value(t), isFalse);
  });

  // Any stored consent lets the mini app sign in without a sheet for those
  // scopes, so the switch must show it and be able to take it back.
  for (final scopes in [
    <String>[],
    ['profile'],
    ['phone', 'profile'],
  ]) {
    testWidgets('sign-in is on and revocable after consent to $scopes', (
      t,
    ) async {
      await SuperAppAuth.consent.grant('u1', app.id, scopes);
      await pump(t);
      expect(value(t), isTrue);

      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(value(t), isFalse);
      expect(await SuperAppAuth.consent.granted('u1', app.id), isEmpty);
    });
  }
}
