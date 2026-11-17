/// Connects a mini app's `go_router` to the Super App shell.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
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

/// A mini app's `go_router`, driven by the shell.
///
/// Nothing is declared twice: the paths the app can be opened at are the
/// routes [GoRouter] already has.
///
/// ```dart
/// final router = MiniRouter.create(routes: [...]);
/// // ... router.dispose() when the app goes away.
/// ```
abstract final class MiniRouter {
  /// The app's router, already connected to the shell: it starts at the
  /// route the shell opened the app at, shows a route the shell asks for
  /// later, opens [home] for a path it has no route for, and takes the
  /// host's back. Disposing the router disconnects it.
  ///
  /// [shell] defaults to the registered one; with none registered (a
  /// preview, a test) the router simply isn't connected. [onBack] runs when
  /// the host goes back and nothing can be popped: return true to keep the
  /// app open. The rest is passed to [GoRouter] as is.
  static GoRouter create({
    required List<RouteBase> routes,
    ShellService? shell,
    String home = '/',
    bool Function(GoRouter router)? onBack,
    GoRouterRedirect? redirect,
    Listenable? refreshListenable,
    List<NavigatorObserver>? observers,
    GlobalKey<NavigatorState>? navigatorKey,
    bool debugLogDiagnostics = false,
  }) {
    final service = shell ?? ShellService.maybeInstance;
    final router = _MiniGoRouter(
      config: redirect == null
          ? RoutingConfig(routes: routes)
          : RoutingConfig(routes: routes, redirect: redirect),
      initialLocation: service?.launchRoute ?? home,
      // Inside a host the host owns back. Without this, every navigation
      // adds an entry to the WebView's history, and the host walks that
      // history (reopening old screens) instead of closing the mini app.
      routerNeglect: service?.isInSuperApp ?? false,
      onException: goHome(home: home),
      refreshListenable: refreshListenable,
      observers: observers,
      navigatorKey: navigatorKey,
      debugLogDiagnostics: debugLogDiagnostics,
    );
    if (service != null) {
      router._binding = attach(
        router,
        shell: service,
        home: home,
        onBack: onBack == null ? null : () => onBack(router),
      );
    }
    return router;
  }

  /// For `GoRouter.onException`: a location no route matches (a launch
  /// route the app doesn't have, say) opens [home] instead of an error page.
  static void Function(BuildContext, GoRouterState, GoRouter) goHome({
    String home = '/',
  }) =>
      (context, state, router) => router.go(home);

  /// Whether [router] has a route for [route] (a path, with or without a
  /// query or fragment).
  static bool handles(GoRouter router, String route) {
    final value = route.trim();
    if (!value.startsWith('/') || value.startsWith('//')) return false;
    final uri = Uri.tryParse(value);
    if (uri == null) return false;
    return !router.configuration.findMatch(uri).isError;
  }

  /// Every path [router] has a route for, read from its route tree: nested
  /// routes joined to their parents, shells looked through. The app's home
  /// (`/`) is left out; it always works.
  static MiniLinks linksOf(GoRouter router) {
    final paths = <String>{};
    void walk(List<RouteBase> routes, String parent) {
      for (final route in routes) {
        var here = parent;
        if (route is GoRoute) {
          here = _join(parent, route.path);
          if (here != '/') paths.add(here);
        }
        walk(route.routes, here);
      }
    }

    walk(router.configuration.routes, '');
    return MiniLinks([for (final path in paths) MiniLink(path)]);
  }

  static String _join(String parent, String path) {
    if (path.startsWith('/')) return path;
    final base = parent.endsWith('/') ? parent : '$parent/';
    return '$base$path';
  }

  /// Connects [router] to the shell ([shell], or the registered one):
  ///
  /// - a route the host asks for while the app is open is shown when the
  ///   router has it, and [home] is shown otherwise; the host is told which
  ///   (`ShellService.routeGuard`);
  /// - the host's back pops the router; with nothing to pop, [onBack]
  ///   decides (return true to keep the app open), and without it the host
  ///   closes the app.
  static MiniRouterBinding attach(
    GoRouter router, {
    ShellService? shell,
    String home = '/',
    bool Function()? onBack,
  }) {
    final service = shell ?? ShellService.instance;
    final previousGuard = service.routeGuard;
    final previousBack = service.backHandler;
    service.routeGuard = (route) => handles(router, route);
    service.backHandler = () {
      if (router.canPop()) {
        router.pop();
        return true;
      }
      return onBack?.call() ?? false;
    };
    final events = service.events.listen((event) {
      if (event is! NavigateEvent) return;
      final target = handles(router, event.route) ? event.route : home;
      if (router.state.uri.toString() != target) router.go(target);
    });
    return MiniRouterBinding._(service, events, previousGuard, previousBack);
  }
}

/// A [GoRouter] that drops its connection to the shell when it is disposed.
class _MiniGoRouter extends GoRouter {
  _MiniGoRouter({
    required RoutingConfig config,
    required String initialLocation,
    required bool routerNeglect,
    required void Function(BuildContext, GoRouterState, GoRouter) onException,
    Listenable? refreshListenable,
    List<NavigatorObserver>? observers,
    GlobalKey<NavigatorState>? navigatorKey,
    bool debugLogDiagnostics = false,
  }) : super.routingConfig(
         routingConfig: ValueNotifier<RoutingConfig>(config),
         initialLocation: initialLocation,
         routerNeglect: routerNeglect,
         onException: onException,
         refreshListenable: refreshListenable,
         observers: observers,
         navigatorKey: navigatorKey,
         debugLogDiagnostics: debugLogDiagnostics,
       );

  MiniRouterBinding? _binding;

  @override
  void dispose() {
    _binding?.dispose();
    _binding = null;
    super.dispose();
  }
}
