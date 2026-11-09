# super_app_manager

Host shell for Flutter super apps: WebView runtime, capability handlers, offline
bundles, keep-alive, drafts, outbox, SSO consent, alarms, and Home Screen
shortcuts.

Mini apps talk to this package through `super_app_bridge`. Shared models live in
`super_app_common`. The full guide is the repo [`ReadMe.md`](../../ReadMe.md).

## Features

- Host a mini app in `MiniAppHostScreen` with origin-locked JS bridge
- Built-in capabilities: camera, scan, location, save file, share, links,
  drafts, outbox, auth, alarms, WebRTC `getUserMedia` + CallKit / PushKit
- Catalog allow-list plus first-use user consent for device capabilities
- Offline zip install and live-origin capture
- Keep-alive of closed WebViews, deep links, Home Screen shortcuts
- `SuperAppManagerUi` to replace every sheet, dialog and overlay
- CLI: `dart run super_app_manager packmini` to zip a Flutter web mini app for `MiniAppEntity.offline`

## Getting started

Set identity once in `main()`:

```dart
SuperAppHost.id = (await PackageInfo.fromPlatform()).packageName;
SuperAppHost.deepLinkScheme = 'superapp';
SuperAppAuth.provider = MyIdpAuthProvider();
SuperAppOutbox.start();
await SuperAppAlarms.start();
await SuperAppCalls.start();
```

On sign-out or account switch, then update `AppConfig.userId`:

```dart
await SuperAppHost.signOut(user.id);
```

That one call drops parked WebViews, native calls, cached tokens, auth and
permission consent, drafts, outbox, and scheduled alarms for that user.

Open a catalog entry:

```dart
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => MiniAppHostScreen(
      miniApp: entity,
      hostScreenType: HostScreenType.embedded,
      config: appConfig,
    ),
  ),
);
```

### Android Gradle (required)

Alarms depend on `flutter_local_notifications`, which requires **core library
desugaring on the application module** (`:app`). From the host **project**
`android/build.gradle.kts` — not `android/app/build.gradle.kts` — apply this
plugin's script **at the top**, before other `subprojects` blocks:

```kotlin
findProject(":super_app_manager")?.let { manager ->
    apply(from = File(manager.projectDir, "host_desugaring.gradle"))
}
```

Skip it and `flutter build apk` fails with:
`Dependency ':flutter_local_notifications' requires core library desugaring to be enabled for :app.`

### Pack an offline bundle

From the **host** (or any Flutter project that depends on this package), not
from a mini app that only imports `super_app_bridge`. The command is
`dart run …` — plain `dart super_app_manager` does nothing unless the package
is globally activated.

```sh
dart run super_app_manager packmini path/to/mini_app
dart run super_app_manager packmini path/to/mini_app build/mini_app_bundles \
  --bundle-version 1.4.0 -- --no-tree-shake-icons
dart run super_app_manager packmini path/to/mini_app --serve 8099
```

| | |
|---|---|
| `[mini_app_dir]` | Flutter app to build (default: current directory) |
| `[out_dir]` | Where the zip is written (default: `build/mini_app_bundles`) |
| `--bundle-version` | Catalog version (default: pubspec `version` + git short sha) |
| `--serve [port]` | Serve `out_dir` afterwards (default port 8099) |
| `--` | Extra `flutter build web` flags (`--no-tree-shake-icons`, `--wasm`, …) |

Env aliases for the same flags: `VERSION`, `BUILD_ARGS`, `SERVE`.

It runs `flutter build web --release --no-web-resources-cdn --base-href / --no-source-maps`
(CanvasKit is bundled, so the zip starts with no network), zips `build/web` with
`index.html` at the root, and prints SHA-256, catalog JSON, and
`--dart-define=DEV_MINI_APP_BUNDLE_*` flags for the dev host.

Paste the printed `"offline": {…}` onto the catalog entry and host the zip over
https. Bump `version` on every release; the host only installs when it changes.

## Additional information

Host customization, catalog fields, and mini-app rules: [`ReadMe.md`](../../ReadMe.md)
and [`docs/MINI_APP_AI_CONTEXT.md`](../../docs/MINI_APP_AI_CONTEXT.md).
