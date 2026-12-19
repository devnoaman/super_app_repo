import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/components/qr_tips_dialog.dart';
import 'package:super_app_manager/src/presentation/dialogs/failed_load_mini_app.dart';
import 'package:super_app_manager/src/presentation/dialogs/loading_mini_app_screen.dart';
import 'package:super_app_manager/src/presentation/dialogs/un_authorized_mini_app_screen.dart';
import 'package:super_app_manager/src/presentation/host_chrome.dart';
import 'package:super_app_manager/super_app_manager.dart';

final _app = MiniAppEntity(
  id: 'events',
  name: 'Events',
  url: 'https://events.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const [],
  apiKey: 'key',
  primaryColor: Colors.teal,
);

Future<BuildContext> _pump(WidgetTester tester, {SuperAppManagerUi? ui}) async {
  late BuildContext captured;
  Widget child = Builder(
    builder: (context) {
      captured = context;
      return const SizedBox();
    },
  );
  if (ui != null) child = SuperAppManagerUiScope(ui: ui, child: child);
  await tester.pumpWidget(MaterialApp(home: child));
  return captured;
}

void main() {
  testWidgets('without a scope, built-in UI is used', (tester) async {
    final context = await _pump(tester);
    final ui = SuperAppManagerUi.of(context);
    expect(ui.loading, isNull);
    expect(ui.buildVerifying(context, _app), isA<Center>());
  });

  testWidgets('custom screen builders receive their details', (tester) async {
    MiniAppErrorDetails? seen;
    final context = await _pump(
      tester,
      ui: SuperAppManagerUi(
        loading: (_, app) => Text('loading ${app.name}'),
        error: (_, details) {
          seen = details;
          return const Text('custom error');
        },
      ),
    );
    final ui = SuperAppManagerUi.of(context);

    expect((ui.buildLoading(context, _app) as Text).data, 'loading Events');

    var retried = false;
    ui.buildError(
      context,
      MiniAppErrorDetails(
        miniApp: _app,
        message: 'net::ERR_FAILED',
        retry: () => retried = true,
      ),
    );
    expect(seen?.message, 'net::ERR_FAILED');
    seen!.retry();
    expect(retried, isTrue);
  });

  testWidgets('custom prompts replace built-in dialogs', (tester) async {
    Uri? asked;
    final context = await _pump(
      tester,
      ui: SuperAppManagerUi(
        externalLink: (_, _, uri) async {
          asked = uri;
          return true;
        },
        scanQr: (_) async => 'QR-123',
        pickLocation: (_) async => const GeoPoint(33.3, 44.4),
        saveFile: (_, details) async => details.suggestedFileName == 'a.pdf',
      ),
    );
    final ui = SuperAppManagerUi.of(context, listen: false);
    final link = Uri.parse('https://maps.example.com');

    expect(await ui.confirmExternalLink(context, _app, link), isTrue);
    expect(asked, link);
    expect(await ui.promptScanQr(context), 'QR-123');
    expect((await ui.promptPickLocation(context))?.latitude, 33.3);
    expect(
      await ui.promptSaveFile(
        context,
        SaveFileDetails(
          miniApp: _app,
          suggestedFileName: 'a.pdf',
          bytes: Uint8List(0),
        ),
      ),
      isTrue,
    );
  });

  testWidgets('report uses a share sheet by default, or sendReport', (
    tester,
  ) async {
    final errorDetails = MiniAppErrorDetails(
      miniApp: _app,
      message: 'net::ERR_FAILED',
      retry: () {},
    );

    var context = await _pump(tester);
    var screen =
        SuperAppManagerUi.of(context).buildError(context, errorDetails)
            as FailedToLoadMiniAppScreen;
    expect(screen.onReport, isNotNull);

    MiniAppReportDetails? sent;
    context = await _pump(
      tester,
      ui: SuperAppManagerUi(
        sendReport: (_, details) async {
          sent = details;
          return true;
        },
      ),
    );
    final ui = SuperAppManagerUi.of(context);
    screen = ui.buildError(context, errorDetails) as FailedToLoadMiniAppScreen;
    expect(await screen.onReport!(), isTrue);
    expect(sent?.kind, MiniAppReportKind.loadFailed);
    expect(sent?.message, 'net::ERR_FAILED');

    final unauthorized =
        ui.buildUnauthorized(
              context,
              MiniAppUnauthorizedDetails(
                miniApp: _app,
                reason: UnauthorizedReason.apiKey,
                close: () {},
              ),
            )
            as UnAuthorizedMiniAppScreen;
    await unauthorized.onReport!();
    expect(sent?.kind, MiniAppReportKind.unauthorized);
    expect(sent?.reason, UnauthorizedReason.apiKey);
  });

  testWidgets('QR tips dialog lists the tips and closes', (tester) async {
    final context = await _pump(tester);
    showQrTipsDialog(context);
    await tester.pumpAndSettle();
    final strings = SuperAppManagerStrings.of(context);
    for (final tip in strings.qrTips) {
      expect(find.text(tip), findsOneWidget);
    }
    await tester.tap(find.text(strings.gotIt));
    await tester.pumpAndSettle();
    expect(find.text(strings.qrTips.first), findsNothing);
  });

  testWidgets('loading overlay is centered in the host stack', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('host')),
          body: Stack(
            children: [
              const ColoredBox(
                color: Colors.white,
                child: SizedBox.expand(),
              ),
              Positioned.fill(child: LoadingMiniAppScreen(miniApp: _app)),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final stack = tester.getRect(find.byType(Stack).first);
    final mark = tester.getRect(find.byType(MiniAppMark));
    expect(mark.center.dy, closeTo(stack.center.dy, 80));
    expect(mark.bottom, lessThan(stack.bottom - 120));
  });

  test('copyWith keeps unspecified builders', () {
    Widget loading(BuildContext _, MiniAppEntity _) => const SizedBox();
    Future<String?> scan(BuildContext _) async => null;
    final ui = SuperAppManagerUi(loading: loading).copyWith(scanQr: scan);
    expect(ui.loading, same(loading));
    expect(ui.scanQr, same(scan));
  });
}
