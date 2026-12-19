import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/keep_alive/super_app_keep_alive.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app(String id) => MiniAppEntity(
  id: id,
  name: id,
  url: 'https://$id.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const ['auth'],
  primaryColor: Colors.teal,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SuperAppKeepAlive.duration = const Duration(minutes: 3);
    SuperAppKeepAlive.maxEntries = 3;
  });

  tearDown(() async {
    await SuperAppKeepAlive.clear();
  });

  test(
    'a hosted mini app that is not on screen does not ask for a standalone navigator',
    () async {
      await expectLater(
        ShellContext(miniApp: _app('dispatch')).openContext(),
        throwsA(
          isA<ShellException>().having(
            (error) => error.message,
            'message',
            'The mini app is not open.',
          ),
        ),
      );
    },
  );

  test(
    'a prepared mini app waits to show UI until that page is dropped',
    () async {
      final app = _app('booking');
      KeepAliveRegistry.park(
        ParkedMiniApp(
          miniApp: app,
          userId: 'u1',
          keepAlive: InAppWebViewKeepAlive(),
          bundleServer: null,
        ),
      );
      final pending = ShellContext(miniApp: app).openContext();
      var settled = false;
      pending.then((_) => settled = true, onError: (_) => settled = true);
      await Future<void>.delayed(Duration.zero);
      expect(settled, isFalse);

      final failed = expectLater(
        pending,
        throwsA(
          isA<ShellException>().having(
            (error) => error.message,
            'message',
            'The mini app is not open.',
          ),
        ),
      );
      await SuperAppKeepAlive.clear(miniAppId: 'booking');
      await failed;
    },
  );
}
