import 'package:material_ui/material_ui.dart';

import 'shell_service_interface.dart';

/// Nested navigator for a mini app. Host system back pops this stack first
/// ([ShellService.popInApp]) and only closes the mini app when it is empty.
class MiniAppNav extends StatelessWidget {
  const MiniAppNav({
    required this.home,
    this.page,
    this.pageKey,
    this.onPagePopped,
    super.key,
  });

  final Widget home;
  final Widget? page;
  final Object? pageKey;
  final VoidCallback? onPagePopped;

  static const _homeKey = ValueKey<String>('mini-app-home');

  @override
  Widget build(BuildContext context) {
    final overlay = page;
    return PopScope(
      canPop: overlay == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ShellService.popInApp();
      },
      child: Navigator(
        key: ShellService.navigatorKey,
        pages: [
          MaterialPage<void>(key: _homeKey, child: home),
          if (overlay != null)
            MaterialPage<void>(
              key: ValueKey<Object>(pageKey ?? overlay.runtimeType),
              child: overlay,
            ),
        ],
        onDidRemovePage: (removed) {
          if (removed.key != _homeKey) onPagePopped?.call();
        },
      ),
    );
  }
}
