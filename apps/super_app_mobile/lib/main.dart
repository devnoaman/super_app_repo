import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' as material_ui;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:super_app_mobile/features/app_config/app_config_provider.dart';
import 'package:super_app_mobile/features/auth/demo_auth_provider.dart';
import 'package:super_app_mobile/features/auth/gudea_auth_provider.dart';
import 'package:super_app_dpop/super_app_dpop.dart';
import 'package:super_app_mobile/features/deep_links/deep_link_handler.dart';
import 'package:super_app_mobile/features/deep_links/shortcut_launch_gate.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_payments/host.dart';
import 'package:super_app_mobile/features/home/presentation/home_screen.dart';
import 'package:super_app_mobile/features/shell/super_app_shell_ui.dart';

import 'package:wakelock_plus/wakelock_plus.dart';

/// Unique to this app; also set as `DEEP_LINK_SCHEME` in `ios/Flutter/*.xcconfig`
/// and `deepLinkScheme` in `android/app/build.gradle.kts`.
const deepLinkScheme = 'superapp';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized(); // Add this line

  SuperAppHost.id = (await PackageInfo.fromPlatform()).packageName;
  SuperAppHost.deepLinkScheme = deepLinkScheme;
  // OpenStreetMap blocks `com.example...`, this demo's app id.
  SuperAppMap.userAgent = 'io.github.devnoaman.super_app_repo';
  // With `--dart-define=GUDEA_ISSUER=http://localhost:8081`, mini app
  // sign-in goes to that Gudea auth server (the Node test one in
  // tool/test_backends/gudea_auth_server). Without it, DemoAuthProvider's
  // fake codes.
  const gudeaIssuer = String.fromEnvironment('GUDEA_ISSUER');
  SuperAppAuth.provider = gudeaIssuer.isEmpty
      ? DemoAuthProvider()
      : await _gudeaProvider(gudeaIssuer);

  // With `--dart-define=PAYMENTS_URL=http://localhost:8083`, mini apps can
  // ask for payments through tool/test_backends/payments_server. Debug only:
  // that server believes any user id. A real host sends its session here.
  const paymentsUrl = String.fromEnvironment('PAYMENTS_URL');
  if (kDebugMode && paymentsUrl.isNotEmpty) {
    SuperAppPayments.install(
      provider: HttpPaymentProvider(
        baseUrl: Uri.parse(paymentsUrl),
        authHeaders: (grant, method, url) async => {
          'authorization': 'Bearer test-user:${grant.userId}',
        },
      ),
    );
  }

  if (kDebugMode) {
    WakelockPlus.enable();
    // The camera mini app's outbox demo posts to this echo service.
    SuperAppOutbox.allowUrl = (app, url) =>
        SuperAppOutbox.sameHostAsMiniApp(app, url) ||
        url.host == 'postman-echo.com';
  }
  // Sends requests mini apps queued while offline or before the app closed.
  SuperAppOutbox.start();
  // Notifications, Home Screen shortcuts and calls are phone features; the
  // web build (for debugging in Chrome) runs without them.
  if (!kIsWeb) {
    await SuperAppAlarms.start();
    await SuperAppShortcuts.start();
    await SuperAppCalls.start(localizedName: 'Super App');
  }
  if (SuperAppLaunch.shortcutMiniAppId == null) {
    final initial = await AppLinks().getInitialLink();
    if (initial != null) {
      final link = MiniAppDeepLink.parse(initial);
      if (link != null && link.fromShortcut) {
        SuperAppLaunch.shortcutMiniAppId = link.miniAppId;
      }
    }
  }
  // Add ProviderScope at the root of the application.

  runApp(
    const ProviderScope(
      child: SuperApp(),
    ),
  );
}

class SuperApp extends ConsumerStatefulWidget {
  const SuperApp({super.key});

  @override
  ConsumerState<SuperApp> createState() => _SuperAppState();
}

class _SuperAppState extends ConsumerState<SuperApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  late final Widget _home;
  late final _deepLinks = DeepLinkHandler(
    ref: ref,
    navigatorKey: _navigatorKey,
    messengerKey: _messengerKey,
  );

  @override
  void initState() {
    super.initState();
    final shortcutId = SuperAppLaunch.shortcutMiniAppId;
    _home = shortcutId != null
        ? ShortcutLaunchGate(miniAppId: shortcutId)
        : const HomeScreen();
    _deepLinks.start();
  }

  @override
  void dispose() {
    _deepLinks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(
      appConfigProvider.select((config) => config.themeMode),
    );
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      title: 'Super App Shell',
      debugShowCheckedModeBanner: false,
      locale: Locale('ar'),
      supportedLocales: [
        Locale('ar'),
        Locale('en'),
      ],
      //
      localizationsDelegates: [
        const SuperAppManagerLocalizations(),
        GlobalMaterialLocalizations.delegate,
        // The packages' own sheets and pages use material_ui, which looks
        // up its own strings and asserts without them.
        material_ui.GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      //
      themeMode: themeMode,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
      ),
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        // brightness: Brightness.light,
      ),
      //
      builder: (context, child) => SuperAppManagerUiScope(
        ui: SuperAppShellUi.manager,
        // material_ui has its own Theme; without one here the packages'
        // sheets stay light in dark mode.
        child: material_ui.Theme(
          data: material_ui.ThemeData(brightness: Theme.of(context).brightness),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: _home,
    );
  }
}

/// DEV: signs in to [issuer] with `GUDEA_PHONE` / `GUDEA_PASSWORD` (the
/// test server's demo user by default), bound to the phone's key.
Future<GudeaAuthProvider> _gudeaProvider(String issuer) async {
  final key = await _deviceKey() ?? SoftwareDpopKey();
  return GudeaAuthProvider(
    issuer: issuer,
    dpopKey: key,
    sessionSource: GudeaPasswordLogin(
      apiBase: '$issuer/api/v1',
      phone: const String.fromEnvironment(
        'GUDEA_PHONE',
        defaultValue: '07700000000',
      ),
      password: const String.fromEnvironment(
        'GUDEA_PASSWORD',
        defaultValue: 'demo-password',
      ),
      key: key,
    ),
  );
}

/// The phone's hardware DPoP key (Secure Enclave / Android Keystore). The
/// dev login runs at each launch, so a new key is fine here; with the real
/// login, create the key right before signing in instead.
/// No hardware (the iOS simulator): null, so an in-memory key is used.
Future<DpopKey?> _deviceKey() async {
  try {
    return await GudeaAuthProvider.loadDeviceKey() ??
        await DeviceDpopKey.create();
  } on DeviceKeyException catch (e) {
    // Simulator, web and desktop have no key hardware: fine for debugging.
    if (!kDebugMode && !kIsWeb) rethrow;
    debugPrint('No hardware DPoP key, using an in-memory one: $e');
    return null;
  }
}
