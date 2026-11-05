import 'package:flutter/widgets.dart';
import 'package:super_app_common/super_app_common.dart';

import '../keep_alive/super_app_keep_alive.dart';
import '../mini_app_entity/mini_app_entity.dart';
import '../presentation/mini_app_host_screen.dart';
import '../ui/super_app_manager_ui.dart';

/// What a [CapabilityHandler] gets to work with: a [BuildContext] for UI
/// (sheets, pages) and, inside the host, the calling mini app.
class ShellContext {
  const ShellContext({this.miniApp, AppConfig? Function()? currentConfig})
    : _currentConfig = currentConfig;

  /// The calling mini app. Null when a mini app runs standalone (native).
  final MiniAppEntity? miniApp;

  final AppConfig? Function()? _currentConfig;

  /// The host's config right now (e.g. the signed-in `userId`).
  AppConfig? get config => _currentConfig?.call();

  /// Navigator key a standalone mini app registers on its `MaterialApp`, so
  /// handlers can show UI without a host.
  static GlobalKey<NavigatorState>? navigatorKey;

  /// The calling mini app's host screen context when inside the Super App,
  /// else the standalone app's navigator context. Null while the mini app is
  /// closed and kept alive, so it can't show UI over the host.
  BuildContext? get context {
    final app = miniApp;
    if (app != null) {
      final host = MiniAppHostScreen.contextOf(app.id);
      if (host != null) return host;
      if (SuperAppKeepAlive.isParked(app.id)) return null;
    }
    return navigatorKey?.currentContext;
  }

  /// [context], or a `notSupported` [ShellException] for handlers that
  /// need UI.
  BuildContext get requireContext {
    final ctx = context;
    if (ctx == null || !ctx.mounted) {
      throw const ShellException(
        ShellErrorCode.notSupported,
        'No BuildContext available. Standalone mini apps must set '
        'ShellContext.navigatorKey on their MaterialApp.',
      );
    }
    return ctx;
  }

  /// The host's [SuperAppManagerUi] (custom or built-in prompts).
  SuperAppManagerUi get ui =>
      SuperAppManagerUi.of(requireContext, listen: false);
}
