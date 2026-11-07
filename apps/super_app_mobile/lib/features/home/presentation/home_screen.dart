import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:shared/shared.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_mobile/features/app_config/app_config_provider.dart';
import 'package:super_app_mobile/features/home/providers/home_provider.dart';
import 'package:super_app_mobile/features/shell/super_app_shell_ui.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch the provider to get the async state (loading, data, error)
    final miniAppsAsyncValue = ref.watch(miniAppsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Super App Home')),

      body: miniAppsAsyncValue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
        data: (apps) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: ElevatedButton(
                  onPressed: () async {
                    try {
                      final url = Uri.parse(
                        'https://uat.gudea.gov.iq/api/v1/auth/login',
                      );
                      final request = await HttpClient().postUrl(url);
                      request.headers.contentType = ContentType.json;
                      request.write(
                        jsonEncode({
                          "phone": "07711223344",
                          "password": "123456789",
                        }),
                      );
                      final response = await request.close();
                      final responseBody = await response
                          .transform(utf8.decoder)
                          .join();
                      final data = jsonDecode(responseBody);

                      if (data['status'] == 'success') {
                        ref
                            .read(appConfigProvider.notifier)
                            .setExchangeToken(data['user']['token'] as String);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Token updated successfully!'),
                            ),
                          );
                        }
                      } else {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Failed to update token '
                                '(${response.statusCode}): '
                                '${data['message'] ?? 'unknown error'}',
                              ),
                            ),
                          );
                        }
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('Get New Token'),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: apps.length,
                  itemBuilder: (context, index) {
                    final miniApp = apps[index];
                    return MiniAppEntityCard(miniApp: miniApp);
                  },
                ),
              ),
            ],
          );
        },
      ),
      // body: Padding(
      //   padding: const EdgeInsets.all(8.0),
      //   child: Wrap(
      //     spacing: 8,
      //     children: [
      //       ElevatedButton(
      //         onPressed: () async {
      //           var img = await AppOperations.openCamera();
      //           print(img);
      //         },
      //         child: Text(
      //           'open camera',
      //         ),
      //       ),
      //       ElevatedButton(onPressed: () {}, child: Text('data')),
      //     ],
      //   ),
      // ),
    );
  }
}

class MiniAppEntityCard extends StatelessWidget {
  const MiniAppEntityCard({super.key, required this.miniApp});
  final MiniAppEntity miniApp;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(8.0),
      color: miniApp.primaryColor.withOpacity(0.1),
      elevation: 0,
      child: ListTile(
        leading: (miniApp.logoUrl == null)
            ? SizedBox()
            : CircleAvatar(
                backgroundColor: miniApp.primaryColor,
                backgroundImage: NetworkImage(miniApp.logoUrl ?? ''),
              ),
        title: Text(
          miniApp.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(miniApp.description ?? ''),
        onTap: () {
          // Navigate to the host screen, passing the selected mini-app.
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MiniAppHost(miniApp: miniApp),
            ),
          );
        },
      ),
    );
  }
}

class MiniAppHost extends ConsumerWidget {
  const MiniAppHost({
    super.key,
    required this.miniApp,
    this.initialRoute,
    this.standalone = false,
  });

  final MiniAppEntity miniApp;
  final String? initialRoute;

  /// Home Screen shortcut: no Super App bar; close returns to Super App Home.
  final bool standalone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SuperAppManagerUiScope(
      ui: SuperAppManagerUi.of(context).copyWith(
        appBar: (context, bar) => _MiniAppHostBar(
          appData: bar.miniApp,
          isScrolled: bar.isScrolled,
          onInfo: bar.showInfo,
          onClose: bar.close,
        ),
        miniAppInfo: (context, info) => SuperAppShellUi.showInfo(
          context,
          info,
          leading: const _AppConfigControls(),
        ),
      ),
      child: MiniAppHostScreen(
        miniApp: miniApp,
        initialRoute: initialRoute,
        config: ref.watch(appConfigProvider),
        hostScreenType: standalone
            ? HostScreenType.fullScreen
            : HostScreenType.embedded,
        onExit: standalone ? () => _exitStandalone(context) : null,
        extendBodyBehindAppBar: true,
        onPageScrolled: (deltaX, deltaY) {
          print("deltaX: $deltaX, deltaY: $deltaY");
        },

        // unauthorizedScreenBuilder: (miniApp) {
        //   return Center(
        //     child: Text("Unauthorized ${miniApp.name}"),
        //   );
        // },
        // loadingScreenBuilder: () {
        //   return const Center(child: FlutterLogo());
        // },
      ),
    );
  }
}

/// Shortcut launches replace the stack with the mini app, so there is
/// nothing to pop. iOS also ignores [SystemNavigator.pop]. Go Home instead.
void _exitStandalone(BuildContext context) {
  SuperAppLaunch.shortcutMiniAppId = null;
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
    (_) => false,
  );
}

// ─── Custom app bar ─────────────────────────────────────────────────────────
class _MiniAppHostBar extends StatelessWidget implements PreferredSizeWidget {
  const _MiniAppHostBar({
    required this.appData,
    required this.onInfo,
    required this.onClose,
    required this.isScrolled,
  });

  final MiniAppEntity appData;
  final VoidCallback onInfo;
  final VoidCallback onClose;
  final bool isScrolled;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  bool get _isDark => appData.primaryColor.computeLuminance() < 0.4;
  Color get _onColor => _isDark ? Colors.white : Colors.black87;

  @override
  Widget build(BuildContext context) {
    final accent = appData.primaryColor;
    final darkerAccent = Color.lerp(accent, Colors.black, 0.32)!;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: isScrolled ? 10 : 0,
          sigmaY: isScrolled ? 10 : 0,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          decoration: isScrolled
              ? BoxDecoration(
                  color: appData.primaryColor,
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      accent.withOpacity(0.82),
                      darkerAccent.withOpacity(0.88),
                    ],
                  ),
                  // border: Border(
                  //   bottom: BorderSide(
                  //     // color: _onColor.withOpacity(0.12),
                  //     width: 0.6,
                  //   ),
                  // ),
                )
              : null,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: kToolbarHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    // ― App logo
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                          BoxShadow(
                            color: accent.withOpacity(0.45),
                            blurRadius: 14,
                            spreadRadius: -2,
                          ),
                        ],
                      ),
                      child: (appData.logoUrl == null)
                          ? SizedBox()
                          : ClipOval(
                              child: Image.network(
                                appData.logoUrl ?? '',
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Center(
                                  child: Text(
                                    appData.name[0],
                                    style: TextStyle(
                                      color: accent,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),

                    // ― Name + version
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appData.name,
                            style: TextStyle(
                              color: _onColor,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              height: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: _onColor.withOpacity(0.55),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'v${appData.version}',
                                style: TextStyle(
                                  color: _onColor.withOpacity(0.65),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.1,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ― Info pill button (reuses existing widget)
                    _InfoIconButton(onTap: onInfo),
                    const SizedBox(width: 8),

                    // ― Close circle button
                    GestureDetector(
                      onTap: onClose,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _onColor.withOpacity(0.16),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _onColor.withOpacity(0.3),
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          color: _onColor,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Frosted info button ────────────────────────────────────────────────────
class _InfoIconButton extends StatelessWidget {
  const _InfoIconButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.35), width: 1),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.info_outline_rounded, color: Colors.white, size: 16),
            SizedBox(width: 5),
            Text(
              'Info',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Info bottom sheet ───────────────────────────────────────────────────────
/// Edits [appConfigProvider]; open mini apps receive each change live.
class _AppConfigControls extends ConsumerWidget {
  const _AppConfigControls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final notifier = ref.read(appConfigProvider.notifier);

    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.dark_mode_outlined),
          title: const Text('Dark mode'),
          value: config.isDark,
          onChanged: (_) => notifier.toggleTheme(),
        ),
        Row(
          children: [
            const Icon(Icons.translate),
            const SizedBox(width: 16),
            const Expanded(child: Text('Language')),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'en', label: Text('EN')),
                ButtonSegment(value: 'ar', label: Text('AR')),
              ],
              selected: {config.deviceLocale ?? 'en'},
              onSelectionChanged: (value) => notifier.setLocale(value.first),
            ),
          ],
        ),
      ],
    );
  }
}
