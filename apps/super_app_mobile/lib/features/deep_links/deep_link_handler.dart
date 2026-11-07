import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_mobile/features/home/presentation/home_screen.dart';
import 'package:super_app_mobile/features/home/providers/home_provider.dart';

/// Opens mini apps from deep links such as `superapp://m/<miniAppId>/settings`
/// (scheme from [SuperAppHost.deepLinkScheme]), and Home Screen shortcuts
/// (`superapp://s/<miniAppId>`).
///
/// The link that launched the app arrives on the same stream, after the
/// catalog has loaded. A cold-start shortcut is owned by
/// `ShortcutLaunchGate`; this handler skips that duplicate.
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
  StreamSubscription<AlarmTap>? _alarms;
  StreamSubscription<CallActionEvent>? _calls;
  String? _openingCallId;

  void start() {
    _links ??= AppLinks().uriLinkStream.listen(open);
    _alarms ??= SuperAppAlarms.taps.listen(_openAlarm);
    _calls ??= SuperAppCalls.actions.listen(_onCallAction);
    final pending = SuperAppCalls.pending;
    if (pending != null) unawaited(_openCall(pending));
  }

  void dispose() {
    _links?.cancel();
    _alarms?.cancel();
    _calls?.cancel();
  }

  void _onCallAction(CallActionEvent event) {
    if (event.action == CallAction.answered) unawaited(_openCall(event.call));
  }

  Future<void> _openCall(CallInfo call) {
    if (_openingCallId == call.callId &&
        MiniAppHostScreen.isOpen(call.miniAppId)) {
      return Future.value();
    }
    _openingCallId = call.callId;
    final id = Uri.encodeComponent(call.miniAppId);
    final route = MiniAppDeepLink.normalizeRoute(call.route) ?? '';
    return open(
      Uri.parse('${SuperAppHost.deepLinkScheme}://m/$id$route'),
    );
  }

  Future<void> _openAlarm(AlarmTap tap) {
    final id = Uri.encodeComponent(tap.miniAppId);
    return open(
      Uri.parse(
        '${SuperAppHost.deepLinkScheme}://m/$id${tap.route ?? ''}',
      ),
    );
  }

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

    if (link.fromShortcut &&
        SuperAppLaunch.shortcutMiniAppId == link.miniAppId) {
      return;
    }

    final route = link.route;
    if (MiniAppHostScreen.isOpen(miniApp.id)) {
      if (route == null) return;
      if (await MiniAppHostScreen.navigate(miniApp.id, route)) return;
    }

    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    if (link.fromShortcut) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => MiniAppHost(miniApp: miniApp, standalone: true),
        ),
        (_) => false,
      );
      return;
    }
    navigator
      ..popUntil((r) => r.isFirst)
      ..push(
        MaterialPageRoute(
          builder: (_) => MiniAppHost(miniApp: miniApp, initialRoute: route),
        ),
      );
  }
}
