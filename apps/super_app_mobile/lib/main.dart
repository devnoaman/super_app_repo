import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:super_app_mobile/features/app_config/app_config_provider.dart';
import 'package:super_app_mobile/features/auth/demo_auth_provider.dart';
import 'package:super_app_mobile/features/deep_links/deep_link_handler.dart';
import 'package:super_app_mobile/features/deep_links/shortcut_launch_gate.dart';
import 'package:super_app_manager/super_app_manager.dart';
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
  SuperAppAuth.provider = DemoAuthProvider();

  if (kDebugMode) {
    WakelockPlus.enable();
    // The camera mini app's outbox demo posts to this echo service.
    SuperAppOutbox.allowUrl = (app, url) =>
        SuperAppOutbox.sameHostAsMiniApp(app, url) ||
        url.host == 'postman-echo.com';
  }
  // Sends requests mini apps queued while offline or before the app closed.
  SuperAppOutbox.start();
  await SuperAppAlarms.start();
  await SuperAppShortcuts.start();
  await SuperAppCalls.start(localizedName: 'Super App');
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
        child: child ?? const SizedBox.shrink(),
      ),
      home: _home,
    );
  }
}
