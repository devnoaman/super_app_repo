import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_mobile/features/home/presentation/home_screen.dart';
import 'package:super_app_mobile/features/home/providers/home_provider.dart';

/// Opens mini apps from deep links such as `superapp://m/<miniAppId>/settings`
/// (scheme from [SuperAppHost.deepLinkScheme]).
///
/// The link that launched the app arrives on the same stream, after the
/// catalog has loaded.
class DeepLinkHandler {
  DeepLinkHandler({
    required this.ref,
    required this.navigatorKey,
    required this.messengerKey,
  });

  final WidgetRef ref;
  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey<ScaffoldMessengerState> messengerKey;

  StreamSubscription<Uri>? _links;

  void start() => _links ??= AppLinks().uriLinkStream.listen(open);

  void dispose() => _links?.cancel();

  Future<void> open(Uri uri) async {
    final link = MiniAppDeepLink.parse(uri);
    if (link == null) return;

    final apps = await ref.read(miniAppsProvider.future);
    final miniApp = apps.where((a) => a.id == link.miniAppId).firstOrNull;
    if (miniApp == null) {
      messengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text('Mini app "${link.miniAppId}" is not available'),
        ),
      );
      return;
    }

    final route = link.route;
    if (MiniAppHostScreen.isOpen(miniApp.id)) {
      if (route == null) return;
      if (await MiniAppHostScreen.navigate(miniApp.id, route)) return;
    }

    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    navigator
      ..popUntil((r) => r.isFirst)
      ..push(
        MaterialPageRoute(
          builder: (_) => MiniAppHost(miniApp: miniApp, initialRoute: route),
        ),
      );
  }
}
