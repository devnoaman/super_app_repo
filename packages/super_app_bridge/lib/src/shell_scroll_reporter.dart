import 'package:flutter/widgets.dart';

import 'shell_service_interface.dart';

/// Reports the current page's vertical scroll offset to the host, which uses
/// it to style its app bar (e.g. turn it opaque once content slides under it).
///
/// A Flutter web mini app draws into a canvas, so the host can't see its
/// scrolling otherwise. Register it once on your `MaterialApp`:
///
/// ```dart
/// final scroll = ShellScrollReporter();
///
/// MaterialApp(
///   navigatorObservers: [scroll],
///   builder: (context, child) => scroll.wrap(child!),
/// )
/// ```
///
/// [wrap] reports while the user scrolls; as a navigator observer it
/// re-reports the offset of the page that becomes visible after a push or pop.
class ShellScrollReporter extends NavigatorObserver {
  /// Uses [ShellService.instance] unless [shell] is given.
  ShellScrollReporter([ShellService? shell]) : _shell = shell;

  final ShellService? _shell;
  ShellService get shell => _shell ?? ShellService.instance;

  Widget wrap(Widget child) => NotificationListener<ScrollNotification>(
    onNotification: (n) {
      _report(n.metrics);
      return false;
    },
    child: NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        _report(n.metrics);
        return false;
      },
      child: child,
    ),
  );

  // Any depth: lists inside a TabBarView / PageView sit below a horizontal
  // scrollable.
  void _report(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return;
    shell.reportScrollOffset(metrics.pixels - metrics.minScrollExtent);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _reportRoute(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _reportRoute(previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _reportRoute(newRoute);

  void _reportRoute(Route<dynamic>? route) {
    if (route is! ModalRoute || route.opaque == false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = route.subtreeContext;
      if (context == null || !context.mounted) return;
      final position = _firstVerticalScrollable(context as Element)?.position;
      shell.reportScrollOffset(
        position == null || !position.hasPixels
            ? 0
            : position.pixels - position.minScrollExtent,
      );
    });
  }

  static ScrollableState? _firstVerticalScrollable(Element root) {
    ScrollableState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement &&
          element.state is ScrollableState &&
          axisDirectionToAxis(
                (element.state as ScrollableState).axisDirection,
              ) ==
              Axis.vertical) {
        found = element.state as ScrollableState;
        return;
      }
      element.visitChildren(visit);
    }

    root.visitChildren(visit);
    return found;
  }
}
