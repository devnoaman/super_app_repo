import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_payments/host.dart';
import 'package:super_app_payments/src/host/payment_page.dart';
import 'package:super_app_payments/src/host/payment_sheet.dart';

final _app = MiniAppEntity(
  id: 'shop',
  name: 'Shop',
  url: 'https://shop.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const ['payment'],
  primaryColor: Colors.teal,
);

PaymentOrder _order({
  String miniAppId = 'shop',
  PaymentOrderStatus status = PaymentOrderStatus.open,
}) => PaymentOrder(
  id: 'pay_1',
  miniAppId: miniAppId,
  status: status,
  payeeName: 'Shop Ltd',
  description: 'Two shirts',
  amount: 10000,
  currency: 'IQD',
  decimals: 0,
  methods: const [
    PaymentMethod(id: 'a', label: 'Wallet A'),
    PaymentMethod(id: 'b', label: 'Wallet B'),
  ],
);

/// Answers `load` with [statuses] in turn, repeating the last one.
class _Provider implements SuperAppPaymentProvider {
  _Provider(this.statuses, {this.startError, this.miniAppId = 'shop'});

  final List<PaymentOrderStatus?> statuses;
  final Object? startError;
  final String miniAppId;
  final started = <String>[];
  int _loads = 0;

  @override
  Future<PaymentOrder> load(PaymentGrant grant, String paymentId) async {
    final status = statuses[_loads.clamp(0, statuses.length - 1)];
    _loads++;
    if (status == null) throw http.ClientException('lost');
    return _order(status: status, miniAppId: miniAppId);
  }

  @override
  Future<PaymentStart> start(
    PaymentGrant grant,
    PaymentOrder order,
    PaymentMethod method,
  ) async {
    started.add(method.id);
    if (startError != null) throw startError!;
    return PaymentStart.page(
      Uri.parse('https://gateway.example/p'),
      Uri.parse('https://pay.example/v1/return'),
    );
  }
}

void main() {
  const open = PaymentOrderStatus.open;
  const paid = PaymentOrderStatus.paid;
  const processing = PaymentOrderStatus.processing;

  late GlobalKey<NavigatorState> navigator;
  late List<Uri> pages;

  setUp(() {
    navigator = GlobalKey<NavigatorState>();
    ShellContext.navigatorKey = navigator;
    pages = [];
    SuperAppConnectivity.debugSetOnline(true);
  });

  Future<void> pumpShell(WidgetTester tester) =>
      tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const SizedBox()),
      );

  Future<PaymentResult> pay(
    SuperAppPaymentProvider provider, {
    String id = 'pay_1',
    String userId = 'u1',
    Set<String> permissions = const {'payment'},
    PaymentPrompt? prompt,
  }) async {
    final handler = RequestPaymentHandler(
      provider: provider,
      prompt:
          prompt ??
          (_, details) async {
            try {
              await details.pay(details.order.methods.first);
            } on ShellException {
              // The mini app gets it.
            }
          },
      openPage: (_, page, _) async => pages.add(page),
      resultDelays: const [Duration.zero, Duration.zero],
    );
    final capability = PaymentCapabilities.requestPayment;
    final response = await CapabilityRegistry([handler]).dispatch(
      jsonDecode(jsonEncode(ShellEnvelope.request(capability, id))),
      ShellContext(
        miniApp: _app,
        currentConfig: () => AppConfig(userId: userId, apiEndpoint: ''),
      ),
      grantedPermissions: permissions,
    );
    return ShellEnvelope.decodeResponse(
      capability,
      jsonDecode(jsonEncode(response)),
    );
  }

  Matcher throwsCode(String code) =>
      throwsA(isA<ShellException>().having((e) => e.code, 'code', code));

  Future<void> expectStatus(
    WidgetTester tester,
    SuperAppPaymentProvider provider,
    PaymentResultStatus status,
  ) async {
    await pumpShell(tester);
    final result = await tester.runAsync(() => pay(provider));
    expect(result!.status, status);
  }

  testWidgets('opens the gateway, then reports what the backend says', (
    tester,
  ) async {
    final provider = _Provider([open, processing, paid]);
    await expectStatus(tester, provider, PaymentResultStatus.paid);
    expect(provider.started, ['a']);
    expect(pages.single.host, 'gateway.example');
  });

  testWidgets('a declined payment is failed', (tester) async {
    await expectStatus(
      tester,
      _Provider([open, PaymentOrderStatus.failed]),
      PaymentResultStatus.failed,
    );
  });

  testWidgets('still processing, or no answer, is pending', (tester) async {
    await expectStatus(
      tester,
      _Provider([open, processing]),
      PaymentResultStatus.pending,
    );
    await expectStatus(
      tester,
      _Provider([open, null]),
      PaymentResultStatus.pending,
    );
  });

  testWidgets('a lost answer to start is pending, not an error', (
    tester,
  ) async {
    await expectStatus(
      tester,
      _Provider([open], startError: http.ClientException('timeout')),
      PaymentResultStatus.pending,
    );
    expect(pages, isEmpty);
  });

  testWidgets('refused because it was just paid elsewhere is paid', (
    tester,
  ) async {
    const refused = ShellException(ShellErrorCode.failed, 'order_paid');
    await expectStatus(
      tester,
      _Provider([open, paid], startError: refused),
      PaymentResultStatus.paid,
    );
  });

  testWidgets('a paid order is not asked for again', (tester) async {
    final provider = _Provider([paid]);
    await expectStatus(tester, provider, PaymentResultStatus.paid);
    expect(provider.started, isEmpty);
  });

  testWidgets('closing the sheet cancels and starts nothing', (tester) async {
    await pumpShell(tester);
    final provider = _Provider([open]);
    await expectLater(
      pay(provider, prompt: (_, _) async {}),
      throwsCode(ShellErrorCode.cancelled),
    );
    expect(provider.started, isEmpty);
  });

  testWidgets('refuses what it must', (tester) async {
    await pumpShell(tester);
    await expectLater(
      pay(_Provider([open], miniAppId: 'other')),
      throwsCode(ShellErrorCode.permissionDenied),
    );
    await expectLater(
      pay(_Provider([open]), permissions: {}),
      throwsCode(ShellErrorCode.permissionDenied),
    );
    await expectLater(
      pay(_Provider([open]), userId: ''),
      throwsCode(ShellErrorCode.unauthenticated),
    );
    await expectLater(
      pay(_Provider([open]), id: '../refunds'),
      throwsCode(ShellErrorCode.invalidRequest),
    );
    await expectLater(
      pay(_Provider([PaymentOrderStatus.expired])),
      throwsCode(ShellErrorCode.failed),
    );
  });

  testWidgets('a sheet that goes away early still reports the payment', (
    tester,
  ) async {
    await pumpShell(tester);
    final provider = _Provider([open, paid]);
    final result = await tester.runAsync(
      () => pay(
        provider,
        prompt: (_, details) async {
          final method = details.order.methods.first;
          // The second tap joins the first payment.
          expect(details.pay(method), same(details.pay(method)));
        },
      ),
    );
    expect(result!.isPaid, isTrue);
    expect(provider.started, hasLength(1));
  });

  group('sheet', () {
    late List<String> methods;
    late Completer<PaymentResult> answer;
    late bool closed;

    Future<void> show(
      WidgetTester tester, {
      PaymentOrder? order,
      PaymentColors colors = const PaymentColors(),
    }) async {
      methods = [];
      closed = false;
      answer = Completer();
      await pumpShell(tester);
      unawaited(
        showPaymentSheet(
          navigator.currentContext!,
          details: PaymentDetails(
            miniApp: _app,
            order: order ?? _order(),
            pay: (method) {
              methods.add(method.id);
              return answer.future;
            },
          ),
          strings: const PaymentStrings(),
          colors: colors,
        ).then((_) => closed = true),
      );
      await tester.pumpAndSettle();
    }

    /// Not pumpAndSettle: the spinner never settles.
    Future<void> step(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> finish(WidgetTester tester, PaymentResultStatus status) async {
      answer.complete(PaymentResult(paymentId: 'pay_1', status: status));
      await step(tester);
    }

    testWidgets('shows who, what and how much, and pays as chosen', (
      tester,
    ) async {
      await show(tester);
      expect(find.text('To Shop Ltd'), findsOneWidget);
      expect(find.text('Two shirts'), findsOneWidget);
      expect(find.text('10,000 IQD', findRichText: true), findsOneWidget);
      await tester.tap(find.text('Wallet B'));
      await tester.pump();
      await tester.tap(find.text('Pay 10,000 IQD'));
      await step(tester);
      expect(methods, ['b']);
    });

    testWidgets('cannot be closed or paid twice while paying', (tester) async {
      await show(tester);
      await tester.tap(find.text('Pay 10,000 IQD'));
      await step(tester);
      expect(find.text('Processing…'), findsOneWidget);
      await tester.tap(find.text('Processing…'));
      await tester.tapAt(const Offset(10, 10));
      await tester.drag(find.text('To Shop Ltd'), const Offset(0, 500));
      await step(tester);
      expect(closed, isFalse);
      expect(methods, hasLength(1));
      await finish(tester, PaymentResultStatus.paid);
      expect(find.text('Payment complete'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
    });

    testWidgets('failed goes back to the methods', (tester) async {
      await show(tester);
      await tester.tap(find.text('Pay 10,000 IQD'));
      await step(tester);
      await finish(tester, PaymentResultStatus.failed);
      expect(find.text('Payment didn’t go through'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Wallet B'), findsOneWidget);
    });

    testWidgets('pending offers no second payment', (tester) async {
      await show(tester);
      await tester.tap(find.text('Pay 10,000 IQD'));
      await step(tester);
      await finish(tester, PaymentResultStatus.pending);
      expect(find.text('Waiting for confirmation'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
    });

    ButtonStyle payButton(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byType(FilledButton)).style!;

    testWidgets('pays with the host’s colours, on every step', (tester) async {
      const green = Color(0xFF4ADE9C);
      const ink = Color(0xFF10130F);
      const words = Color(0xFF0B7A45);
      await show(
        tester,
        colors: const PaymentColors(
          button: green,
          onButton: ink,
          accent: words,
        ),
      );
      void isGreen() {
        final style = payButton(tester);
        expect(style.backgroundColor!.resolve({}), green);
        expect(style.foregroundColor!.resolve({}), ink);
      }

      isGreen();
      expect(tester.widget<Icon>(find.byIcon(Icons.check_circle)).color, words);
      await tester.tap(find.text('Pay 10,000 IQD'));
      await step(tester);
      final busy = payButton(tester);
      expect(busy.foregroundColor!.resolve({WidgetState.disabled}), ink);
      await finish(tester, PaymentResultStatus.failed);
      isGreen();
    });

    testWidgets('without colours it stays the shell’s blue', (tester) async {
      await show(tester);
      final style = payButton(tester);
      expect(style.backgroundColor!.resolve({}), ShellColor.confirm);
      expect(style.foregroundColor!.resolve({}), Colors.white);
    });

    testWidgets('a screen reader hears the way out once', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester);
      await tester.tap(find.text('Pay 10,000 IQD'));
      await step(tester);
      await finish(tester, PaymentResultStatus.failed);
      expect(tester.getSemantics(find.text('Close')).label, 'Close');
      semantics.dispose();
    });

    testWidgets('fits a small screen with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await show(tester, order: _order(status: processing));
      expect(tester.takeException(), isNull);
      // The button is on screen without scrolling, and the result fits too.
      await tester.tap(find.text('Pay 10,000 IQD'));
      await step(tester);
      expect(methods, hasLength(1));
      await finish(tester, PaymentResultStatus.failed);
      expect(find.text('Try again'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('amounts use the decimals the backend sent', () {
    final dollars = PaymentOrder.fromJson({
      'id': 'pay_1',
      'miniAppId': 'shop',
      'status': 'something_new',
      'payeeName': 'Shop',
      'amount': 1050,
      'currency': 'USD',
      'decimals': 2,
      'methods': <Object>[],
    });
    expect(formatPaymentAmount(dollars, const PaymentStrings()), '10.50 USD');
    expect(formatPaymentAmount(_order(), const PaymentStringsAr()), '10,000 د.ع');
    expect(dollars.status, PaymentOrderStatus.review);
  });

  test('gateway page navigation', () {
    final back = Uri.parse('https://pay.example/v1/return');
    PaymentNavigation go(String url, {bool debug = false}) =>
        decidePaymentNavigation(Uri.parse(url), back, debug: debug);
    expect(go('https://bank.example/3ds'), PaymentNavigation.allow);
    expect(go('$back?token=x'), PaymentNavigation.finished);
    expect(
      go('https://evil.example/?u=https://pay.example/v1/return'),
      PaymentNavigation.allow,
    );
    expect(go('http://bank.example'), PaymentNavigation.block);
    expect(go('http://localhost:8083/x', debug: true), PaymentNavigation.allow);
    expect(go('http://localhost:8083/x'), PaymentNavigation.block);
    expect(go('javascript:alert(1)'), PaymentNavigation.block);
    expect(go('mybank://pay'), PaymentNavigation.openApp);
    expect(
      go('${SuperAppHost.deepLinkScheme}://m/shop'),
      PaymentNavigation.block,
    );
  });

  test('http provider needs https', () {
    HttpPaymentProvider build(String url) => HttpPaymentProvider(
      baseUrl: Uri.parse(url),
      authHeaders: (_, _, _) async => {},
    );
    build('https://pay.example');
    expect(() => build('ftp://pay.example'), throwsArgumentError);
    expect(() => build('/v1'), throwsArgumentError);
  });

  test('text that hides or reorders itself is cleaned', () {
    final order = PaymentOrder.fromJson({
      'id': 'p',
      'miniAppId': 'shop',
      'status': 'open',
      'payeeName': 'Shop\u202E Ltd',
      'description': 'Two\nshirts',
      'amount': 1,
      'currency': 'IQD',
      'decimals': 0,
      'methods': const [],
    });
    expect(order.payeeName, 'Shop Ltd');
    expect(order.description, 'Two shirts');
  });

  test('http provider: refused and lost answers differ', () async {
    final grant = PaymentGrant(miniApp: _app, userId: 'u1');
    HttpPaymentProvider provider(int status, Object body) =>
        HttpPaymentProvider(
          baseUrl: Uri.parse('https://pay.example/api'),
          authHeaders: (grant, _, _) async => {
            'authorization': 'Bearer ${grant.userId}',
          },
          client: MockClient((request) async {
            expect(request.headers['authorization'], 'Bearer u1');
            expect(request.url.path, '/api/v1/app/payments/pay_1');
            return http.Response(jsonEncode(body), status);
          }),
        );
    await expectLater(
      provider(409, {'error': 'order_paid'}).load(grant, 'pay_1'),
      throwsA(
        isA<ShellException>().having((e) => e.message, 'message', 'order_paid'),
      ),
    );
    for (final status in [429, 500, 502]) {
      await expectLater(
        provider(status, {}).load(grant, 'pay_1'),
        throwsA(isA<http.ClientException>()),
      );
    }
  });
}
