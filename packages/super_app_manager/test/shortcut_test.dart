import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/src/shortcuts/local_shortcut_pinner.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app(String id) => MiniAppEntity(
  id: id,
  name: id,
  url: 'https://$id.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const [],
  apiKey: 'key',
  primaryColor: Colors.teal,
);

class _FakePinner implements ShortcutPinner {
  String? pending;
  final pinned = <String>[];

  @override
  Future<ShortcutPinResult> pin({
    required String id,
    required String name,
    required int color,
    required String uri,
    Uint8List? iconBytes,
  }) async {
    pinned.add(id);
    return ShortcutPinResult.pinned;
  }

  @override
  Future<String?> takePendingLaunch() async {
    final id = pending;
    pending = null;
    return id;
  }
}

void main() {
  setUp(SuperAppShortcuts.debugReset);
  tearDown(SuperAppShortcuts.debugReset);

  test('InMemoryShortcutPinner records pin requests', () async {
    final pinner = SuperAppShortcuts.pinner as InMemoryShortcutPinner;
    await SuperAppShortcuts.pin(_app('events'));
    expect(pinner.pinned, hasLength(1));
    expect(pinner.pinned.single.id, 'events');
    expect(pinner.pinned.single.uri, 'superapp://s/events');
    expect(pinner.pinned.single.name, 'events');
  });

  test('start reads a pending shortcut launch', () async {
    final pinner = _FakePinner()..pending = 'events';
    SuperAppShortcuts.pinner = pinner;
    await SuperAppShortcuts.start();
    expect(SuperAppLaunch.shortcutMiniAppId, 'events');
    expect(pinner.pending, isNull);
  });

  test('LocalShortcutPinner maps channel results', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('super_app_manager/shortcuts');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'takePendingLaunch') return 'camera';
          if (call.method == 'pin') {
            expect(call.arguments['id'], 'events');
            expect(call.arguments['uri'], 'superapp://s/events');
            return 'canceled';
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final pinner = LocalShortcutPinner(channel: channel);
    expect(await pinner.takePendingLaunch(), 'camera');
    expect(
      await pinner.pin(
        id: 'events',
        name: 'Events',
        color: 0xFF008080,
        uri: 'superapp://s/events',
      ),
      ShortcutPinResult.canceled,
    );
  });

  testWidgets('Add to Home Screen records on the pinner', (tester) async {
    final pinner = SuperAppShortcuts.pinner as InMemoryShortcutPinner;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddToHomeScreenButton(
            miniApp: _app('events'),
            foreground: Colors.black,
            borderColor: Colors.teal,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Add to Home Screen'));
    await tester.pumpAndSettle();
    expect(pinner.pinned.single.id, 'events');
  });
}
