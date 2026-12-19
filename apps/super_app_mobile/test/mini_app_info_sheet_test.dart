import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_mobile/features/shell/super_app_shell_ui.dart';

void main() {
  testWidgets('the info sheet shows and revokes the signed-in user\'s consent', (
    tester,
  ) async {
    SuperAppAuth.consent = InMemoryAuthConsentStore();
    await SuperAppAuth.consent.grant('123456', 'events', ['profile', 'phone']);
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

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [SuperAppManagerLocalizations()],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => SuperAppShellUi.showInfo(
              context,
              MiniAppInfoDetails(
                miniApp: app,
                userId: '123456',
                reload: () {},
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final toggle = find.byType(Switch);
    expect(tester.widget<Switch>(toggle).value, isTrue);

    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(await SuperAppAuth.consent.granted('123456', 'events'), isEmpty);
  });
}
