# super_app_go_router

Connects a mini app's `go_router` to the Super App shell, from the app's one
list of links.

```dart
const links = MiniLinks([
  MiniLink('/new', title: 'New leave request', titleAr: 'طلب إجازة جديد'),
  MiniLink('/requests/:id'),
]);

final router = GoRouter(
  initialLocation: MiniRouter.initialLocation(links, shell.launchRoute),
  onException: MiniRouter.goHome(),
  routes: [...],
);
final binding = MiniRouter.attach(router, links); // binding.dispose() with the router
```

`attach` then:

- opens a route the host asks for while the app is open, or the app's home
  when the app doesn't declare it, and tells the host which it was;
- takes the host's back: pops the router, or lets the host close the app;
- in debug builds, fails at start when a declared link isn't a route.

The same `links` are what `web/routes.json` in the pack says. Keep the file
in step with a test:

```dart
import 'package:super_app_bridge/mini_links_export.dart';

test('web/routes.json matches the links', () => syncMiniLinksFile(links));
```
