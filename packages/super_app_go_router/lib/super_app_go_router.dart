/// Connects a mini app's `go_router` to the Super App shell.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:super_app_bridge/super_app_bridge.dart';
import 'package:super_app_common/models/shell_event.dart';

export 'package:super_app_bridge/super_app_bridge.dart' show MiniLink, MiniLinks;

/// What [MiniRouter.attach] set up; [dispose] it with the router.
class MiniRouterBinding {
  MiniRouterBinding._(this._shell, this._events, this._previousGuard, this._previousBack);

  final ShellService _shell;
  final StreamSubscription<ShellEvent> _events;
  final bool Function(String route)? _previousGuard;
  final bool Function()? _previousBack;

  void dispose() {
    _events.cancel();
    _shell.routeGuard = _previousGuard;
    _shell.backHandler = _previousBack;
  }
}

/// A mini app's `go_router`, driven by the shell and by the app's
/// [MiniLinks].
abstract final class MiniRouter {
  /// Where the app starts: the route the shell opened it at when the app
  /// declares it, otherwise [home]. Pass it as `GoRouter.initialLocation`.
  static String initialLocation(
    MiniLinks links,
    String? launchRoute, {
    String home = '/',
  }) => launchRoute != null && links.handles(launchRoute) ? launchRoute : home;

  /// For `GoRouter.onException`: a location no route matches opens [home]
  /// instead of an error page.
  static void Function(BuildContext, GoRouterState, GoRouter) goHome({
    String home = '/',
  }) =>
      (context, state, router) => router.go(home);

  /// The declared links [router] has no route for. Empty when the list and
  /// the router agree; [attach] asserts that, and a test can too.
  static List<MiniLink> unhandled(GoRouter router, MiniLinks links) => [
    for (final link in links.links)
      if (router.configuration.findMatch(Uri.parse(link.sample())).isError)
        link,
  ];

  /// Connects [router] to the shell ([shell], or the registered one):
  ///
  /// - a route the host asks for while the app is open is shown when the
  ///   app declares it, and [home] is shown otherwise; the host is told
  ///   which (`ShellService.routeGuard`);
  /// - the host's back pops the router; with nothing to pop, [onBack]
  ///   decides (return true to keep the app open), and without it the host
  ///   closes the app.
  static MiniRouterBinding attach(
    GoRouter router,
    MiniLinks links, {
    ShellService? shell,
    String home = '/',
    bool Function()? onBack,
  }) {
    final service = shell ?? ShellService.instance;
    assert(() {
      final missing = unhandled(router, links);
      if (missing.isEmpty) return true;
      throw FlutterError(
        'These links are declared but the router has no route for them: '
        '${missing.map((link) => link.path).join(', ')}.',
      );
    }());

    final previousGuard = service.routeGuard;
    final previousBack = service.backHandler;
    service.routeGuard = links.handles;
    service.backHandler = () {
      if (router.canPop()) {
        router.pop();
        return true;
      }
      return onBack?.call() ?? false;
    };
    final events = service.events.listen((event) {
      if (event is! NavigateEvent) return;
      final target = links.handles(event.route) ? event.route : home;
      if (router.state.uri.toString() != target) router.go(target);
    });
    return MiniRouterBinding._(service, events, previousGuard, previousBack);
  }
}
