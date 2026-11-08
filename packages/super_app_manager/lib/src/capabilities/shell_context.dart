import 'dart:async';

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
  /// closed, preparing off-screen, or kept alive, so it can't show UI over
  /// the host.
  BuildContext? get context {
    final app = miniApp;
    if (app != null) {
      final host = MiniAppHostScreen.contextOf(app.id);
      if (host != null) return host;
      if (SuperAppKeepAlive.isParked(app.id) ||
          MiniAppHostScreen.isPreparing(app.id)) {
        return null;
      }
    }
    return navigatorKey?.currentContext;
  }

  /// [context], or a `notSupported` [ShellException] for handlers that
  /// need UI right now. A hosted mini app that is only preparing or parked
  /// should use [openContext] instead of failing here.
  BuildContext get requireContext {
    final ctx = context;
    if (ctx != null && ctx.mounted) return ctx;
    throw miniApp == null ? _standaloneContext : _closedContext;
  }

  /// The open host screen, waiting while this mini app is still off-screen.
  ///
  /// Background prepare and keep-alive must not show consent or other sheets
  /// over the Super App. The call finishes when the user opens the mini app,
  /// or fails if that page is dropped before it opens.
  Future<BuildContext> openContext() {
    final ready = context;
    if (ready != null && ready.mounted) return Future.value(ready);
    final app = miniApp;
    if (app == null) return Future.error(_standaloneContext);
    if (!_hostedCanSurface(app.id)) return Future.error(_closedContext);
    return _waiting[app.id] ??= _waitUntilOpen(app.id);
  }

  /// The host's [SuperAppManagerUi] when a screen is already up. Off-screen
  /// calls get the built-in prompts; show them from [openContext].
  SuperAppManagerUi get ui {
    final host = context;
    if (host == null || !host.mounted) return const SuperAppManagerUi();
    return SuperAppManagerUi.of(host, listen: false);
  }

  static final _waiting = <String, Future<BuildContext>>{};

  static const _standaloneContext = ShellException(
    ShellErrorCode.notSupported,
    'No BuildContext available. Standalone mini apps must set '
    'ShellContext.navigatorKey on their MaterialApp.',
  );

  static const _closedContext = ShellException(
    ShellErrorCode.notSupported,
    'The mini app is not open.',
  );

  static bool _hostedCanSurface(String id) =>
      MiniAppHostScreen.isOpen(id) ||
      MiniAppHostScreen.isPreparing(id) ||
      SuperAppKeepAlive.isParked(id);

  static Future<BuildContext> _waitUntilOpen(String id) {
    final completer = Completer<BuildContext>();
    late final void Function() listener;
    listener = () {
      if (completer.isCompleted) return;
      final host = MiniAppHostScreen.contextOf(id);
      if (host != null && host.mounted) {
        HostUiGate.remove(listener);
        _waiting.remove(id);
        completer.complete(host);
        return;
      }
      if (!_hostedCanSurface(id)) {
        HostUiGate.remove(listener);
        _waiting.remove(id);
        completer.completeError(_closedContext);
      }
    };
    HostUiGate.add(listener);
    scheduleMicrotask(listener);
    return completer.future;
  }
}
