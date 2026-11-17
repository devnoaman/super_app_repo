import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:super_app_go_router/super_app_go_router.dart';

const _links = MiniLinks([
  MiniLink('/new', title: 'New'),
  MiniLink('/chats/:id'),
]);

GoRouter _router(List<String> paths) => GoRouter(
  routes: [
    for (final path in paths)
      GoRoute(path: path, builder: (context, state) => const SizedBox()),
  ],
);

void main() {
  test('the app starts at the launch route only when it declares it', () {
    expect(MiniRouter.initialLocation(_links, null), '/');
    expect(MiniRouter.initialLocation(_links, '/new?from=home'), '/new?from=home');
    expect(MiniRouter.initialLocation(_links, '/chats/9'), '/chats/9');
    expect(MiniRouter.initialLocation(_links, '/settings'), '/');
    expect(MiniRouter.initialLocation(_links, '/settings', home: '/home'), '/home');
  });

  test('a router with a route for every link has nothing unhandled', () {
    final router = _router(['/', '/new', '/chats/:id']);
    addTearDown(router.dispose);
    expect(MiniRouter.unhandled(router, _links), isEmpty);
  });

  test('a declared link without a route is reported', () {
    final router = _router(['/', '/new']);
    addTearDown(router.dispose);
    expect(
      MiniRouter.unhandled(router, _links).map((link) => link.path),
      ['/chats/:id'],
    );
  });
}
