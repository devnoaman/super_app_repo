# super_app_go_router

Connects a mini app's `go_router` to the Super App shell. Nothing is
declared twice: the paths the app can be opened at are the routes the
router already has.

```dart
final router = MiniRouter.create(routes: [...]);
```

That is all an app writes. The router then:

- starts at the route the shell opened the app at;

- opens a route the host asks for while the app is open, or the app's home
  when the router has no such route, and tells the host which it was;
- takes the host's back: pops the router, or lets the host close the app;
- disconnects from the shell when it is disposed.

An app that builds its own `GoRouter` can call `MiniRouter.attach(router)`
instead and dispose the returned binding itself.

`MiniRouter.linksOf(router)` lists every path the router has, and
`MiniRouter.handles(router, path)` answers for one.

The pack's `routes.json` (what a manager is offered when choosing where
something opens) is written by the host project's pack script from the app's
route annotations; the app keeps no list.
