import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/src/models/mini_app_status.dart';
import 'package:super_app_manager/src/presentation/mini_app_host_controller.dart';
import 'package:super_app_manager/super_app_manager.dart';

void main() {
  test('a finished document stays on the loading cover until the bridge', () {
    final host = MiniAppHostController(
      MiniAppEntity(
        id: 'booking',
        name: 'Booking',
        url: 'https://booking.example.com',
        version: '1.0.0',
        requiredVersion: '1.0.0',
        requiredPermissions: const ['auth'],
        primaryColor: Colors.teal,
      ),
    );
    addTearDown(host.dispose);

    host.reportLoadProgress(40);
    expect(host.value.loadProgress, 0.4);
    expect(host.value.pageLoaded, isFalse);

    host.reportLoadProgress(100);
    expect(host.value.pageLoaded, isTrue);
    expect(host.value.status, isA<Loading>());

    host.showLoading();
    expect(host.value.pageLoaded, isFalse);
    expect(host.value.loadProgress, 0);
  });
}
