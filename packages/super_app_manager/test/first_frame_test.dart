import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/src/models/mini_app_status.dart';
import 'package:super_app_manager/src/presentation/mini_app_host_controller.dart';
import 'package:super_app_manager/super_app_manager.dart';

void main() {
  late MiniAppHostController host;

  setUp(() {
    host = MiniAppHostController(
      MiniAppEntity(
        id: 'mandubi',
        name: 'Mandubi',
        url: 'https://mandubi.example.com',
        version: '1.0.0',
        requiredVersion: '1.0.0',
        requiredPermissions: const ['auth'],
        primaryColor: Colors.teal,
      ),
    );
  });

  tearDown(() => host.dispose());

  Future<bool> drawing() async => true;
  Future<bool> drawn() async => false;

  testWidgets('the cover stays until the first frame, not the first call', (
    tester,
  ) async {
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawing);
    await tester.pump(const Duration(seconds: 3));
    expect(host.value.status, isA<Loading>());
    // It can be talked to meanwhile.
    expect(host.value.bridgeReady, isTrue);

    host.firstFrameDrawn();
    expect(host.value.status, isA<Verified>());
  });

  testWidgets('a page that never paints is shown after a while', (
    tester,
  ) async {
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawing);
    await tester.pump(
      MiniAppHostController.firstFrameTimeout - const Duration(seconds: 1),
    );
    expect(host.value.status, isA<Loading>());

    await tester.pump(const Duration(seconds: 1));
    expect(host.value.status, isA<Verified>());
  });

  testWidgets('a page that is painted, or not Flutter, is shown at once', (
    tester,
  ) async {
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawn);
    await tester.pump();
    expect(host.value.status, isA<Verified>());
  });

  testWidgets('so is one that cannot be asked, and one off screen', (
    tester,
  ) async {
    host.bridgeAnswered(
      Verified(),
      awaitsFirstFrame: () async => throw StateError('gone'),
    );
    await tester.pump();
    expect(host.value.status, isA<Verified>());

    host.showLoading();
    host.bridgeAnswered(Verified());
    expect(host.value.status, isA<Verified>());
  });

  testWidgets('more bridge calls do not uncover it', (tester) async {
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawing);
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawn);
    await tester.pump();
    expect(host.value.status, isA<Loading>());
    host.firstFrameDrawn();
  });

  testWidgets('a loaded page that is drawing is not taken for a silent one', (
    tester,
  ) async {
    final before = MiniAppHostController.handshakeTimeout;
    addTearDown(() => MiniAppHostController.handshakeTimeout = before);
    MiniAppHostController.handshakeTimeout = const Duration(seconds: 2);

    host.markPageLoaded();
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawing);
    host.reportLoadProgress(100);
    await tester.pump(const Duration(seconds: 5));
    expect(host.value.status, isA<Loading>());
    host.firstFrameDrawn();
  });

  testWidgets('a silent page is still shown', (tester) async {
    host.markPageLoaded();
    await tester.pump(MiniAppHostController.handshakeTimeout);
    expect(host.value.status, isA<Verified>());
  });

  testWidgets('after a reload the new page has to paint too', (tester) async {
    final late = Completer<bool>();
    host.bridgeAnswered(Verified(), awaitsFirstFrame: () => late.future);
    host.showLoading();
    // The answer about the old page changes nothing.
    late.complete(false);
    await tester.pump(MiniAppHostController.firstFrameTimeout);
    expect(host.value.status, isA<Loading>());
    expect(host.value.bridgeReady, isFalse);

    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawing);
    await tester.pump(const Duration(seconds: 1));
    expect(host.value.status, isA<Loading>());
    host.firstFrameDrawn();
    expect(host.value.status, isA<Verified>());
  });

  testWidgets('a refused mini app stays covered when it paints', (
    tester,
  ) async {
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawing);
    host.bridgeAnswered(const Unauthorized(UnauthorizedReason.apiKey));
    host.firstFrameDrawn();
    await tester.pump(MiniAppHostController.firstFrameTimeout);
    expect(host.value.status, isA<Unauthorized>());
  });

  testWidgets('a failed load stays failed when the page paints', (
    tester,
  ) async {
    host.bridgeAnswered(Verified(), awaitsFirstFrame: drawing);
    host.loadFailed('gone');
    host.firstFrameDrawn();
    await tester.pump(MiniAppHostController.firstFrameTimeout);
    expect(host.value.status, isA<Error>());
  });
}
