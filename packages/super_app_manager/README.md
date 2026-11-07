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

## Additional information

Host customization, catalog fields, and mini-app rules: [`ReadMe.md`](../../ReadMe.md)
and [`docs/MINI_APP_AI_CONTEXT.md`](../../docs/MINI_APP_AI_CONTEXT.md).
