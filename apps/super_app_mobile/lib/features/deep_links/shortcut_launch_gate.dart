import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_app_mobile/features/home/presentation/home_screen.dart';
import 'package:super_app_mobile/features/home/providers/home_provider.dart';

/// Cold-start from `superapp://s/<id>`: wait for the catalog, then open that
/// mini app as the first Flutter screen (no Super App Home).
class ShortcutLaunchGate extends ConsumerWidget {
  const ShortcutLaunchGate({super.key, required this.miniAppId});

  final String miniAppId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(miniAppsProvider);
    return apps.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        body: Center(child: Text('Error: $err')),
      ),
      data: (list) {
        final miniApp = list.where((a) => a.id == miniAppId).firstOrNull;
        if (miniApp == null) {
          return const HomeScreen();
        }
        return MiniAppHost(miniApp: miniApp, standalone: true);
      },
    );
  }
}
