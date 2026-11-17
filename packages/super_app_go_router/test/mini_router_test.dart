import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:super_app_go_router/super_app_go_router.dart';

Widget _page(BuildContext context, GoRouterState state) => const SizedBox();

GoRouter _router() => GoRouter(
  routes: [
    ShellRoute(
      builder: (context, state, child) => child,
      routes: [
        GoRoute(path: '/', builder: _page),
        GoRoute(
          path: '/team',
          builder: _page,
          routes: [
            GoRoute(
              path: 'requests',
              builder: _page,
              routes: [GoRoute(path: ':id', builder: _page)],
            ),
          ],
        ),
      ],
    ),
    GoRoute(path: '/chats/:id', builder: _page),
    GoRoute(path: '/new', redirect: (context, state) => '/team'),
  ],
);

void main() {
  test('create builds a router that works with no shell registered', () {
    final router = MiniRouter.create(
      routes: [
        GoRoute(path: '/', builder: _page),
        GoRoute(path: '/inbox', builder: _page),
      ],
    );
    expect(MiniRouter.handles(router, '/inbox'), isTrue);
    expect(MiniRouter.handles(router, '/nope'), isFalse);
    expect(
      MiniRouter.linksOf(router).links.map((link) => link.path),
      ['/inbox'],
    );
    router.dispose();
  });

  test('the links are the routes the router has, nested and inside shells', () {
    final router = _router();
    addTearDown(router.dispose);
    expect(
      MiniRouter.linksOf(router).links.map((link) => link.path),
      unorderedEquals([
        '/team',
        '/team/requests',
        '/team/requests/:id',
        '/chats/:id',
        '/new',
      ]),
    );
  });

  test('a route is handled only when the router has it', () {
    final router = _router();
    addTearDown(router.dispose);
    expect(MiniRouter.handles(router, '/'), isTrue);
    expect(MiniRouter.handles(router, '/team/requests'), isTrue);
    expect(MiniRouter.handles(router, '/team/requests/7?tab=notes'), isTrue);
    expect(MiniRouter.handles(router, '/chats/42'), isTrue);
    expect(MiniRouter.handles(router, '/new'), isTrue);
    expect(MiniRouter.handles(router, '/settings'), isFalse);
    expect(MiniRouter.handles(router, '/chats'), isFalse);
    expect(MiniRouter.handles(router, 'https://example.com/team'), isFalse);
    expect(MiniRouter.handles(router, '//team'), isFalse);
  });
}
