# Super app manager Monorepo

Welcome to the Super app manager repository! This project implements a robust "Super App" architecture using Flutter, allowing a host application (`super_gudea`) to run and interact with multiple "Mini Apps" (`apps/*`).

The system is designed to be **Platform Agnostic**:
- **On Web**: Mini Apps run inside an `InAppWebView` within the Super App. They leverage `dart:js_interop` to communicate with the host.
- **On Mobile (Standalone)**: Mini Apps can be compiled and run as distinct native apps for testing or standalone usage. They leverage `super_app_manager` directly to access native features.

---

## 📚 Deep Dive: Packages & Architecture

The repository functionality is distributed across three core packages in the `packages/` directory. Understanding these is key to developing Mini Apps.

### 1. `super_app_common`
**"The Shared Language"**

- **Responsibility**: Contains data models, events, and constants shared between the Super App, Mini Apps, and the Bridge. It has ZERO dependencies on Flutter UI or native plugins, making it lightweight.
- **Key Components**:
  - `AppConfig`: Defines the configuration passed from Super App to Mini App (User ID, Theme, Locale, API Endpoints).
  - `Capabilities` / `ShellCapability`: The catalog of operations a mini app can ask the shell for (`pickImage`, `scanQr`, `share`, ...), each with its permission and JSON codecs.
  - `ShellException` / `ShellErrorCode`: How failures (`cancelled`, `permissionDenied`, ...) reach the mini app.
  - `ShellEvent`: Host-pushed events.
  - `MiniAppEntity`: Metadata for a Mini App (ID, Name, Icon, URL).
- **Usage**: Import this in every project to ensure type safety when passing data around.

### 2. `super_app_bridge`
**"The Communication Layer"**

- **Responsibility**: Abstract the specific implementation of "Shell" services. It allows the Mini App to say "I want the camera" without worrying if it's running inside a WebView or as a standalone app.
- **Key Components**:
  - `ShellService` (Interface): `invoke(capability, request)` plus typed shortcuts (`await shell.pickImage()`, `shell.share(...)`), `config`, `runtime`, `launchRoute`, `hostId`.
  - `getShellService()`: A factory function that **automatically** returns the correct implementation:
    - **Web**: Returns `WebShellService` (one `shellInvoke` JS handler; the result comes back as the Promise value).
    - **Mobile**: Returns `MobileShellService` (runs the same handlers in-process through `CapabilityRegistry`).
- **Usage**: Mini Apps depend on this package to interact with the outside world. They should **never** directly depend on native plugins like `image_picker` if they want to remain compatible with the Super App Shell.

### 3. `super_app_manager`
**"The Enforcer & Provider"**

- **Responsibility**: Contains the **heavy implementation** of native features and the hosting logic. It includes the actual code that opens the camera, scans QR codes, or manages the WebView.
- **Key Components**:
  - `CapabilityRegistry` + `CapabilityHandler`s: The native implementation of every capability (`PickImageHandler`, `ShareHandler`, ...), used by both the host WebView and standalone mini apps.
  - `ShellContext`: Gives handlers a `BuildContext` (host or standalone navigator).
  - `MiniAppHostScreen`: The UI widget that hosts a Web Mini App inside the Super App.
  - `SuperAppHost.signOut(userId)`: one call on logout — parked WebViews, tokens, consent, drafts, outbox, alarms.
  - **Native Plugin Management**: This package aggregates dependencies like `image_picker`, `mobile_scanner`, `geolocator`.
- **Usage**:
  - **In Super App**: Used to provide the environment for Mini Apps.
  - **In Mini App (Standalone Mobile)**: Used as a dev/runtime dependency to provide native capabilities when *not* running inside the Super App.

---

## 🛠 How to Create a New Mini App

Follow this guide to create a new Mini App that works seamlessly in both Web (Super App) and Mobile (Standalone) modes.

### Step 1: Create the Project
Navigate to the `apps/` directory and create a new Flutter project.
```bash
cd apps
flutter create --platforms=web,ios,android my_new_mini_app
```

### Step 2: Configure Dependencies (`pubspec.yaml`)
Add the necessary repo packages.
- `super_app_bridge`: Required for shell communication.
- `super_app_common`: Required for models.
- `super_app_manager`: Required **only** for standalone mobile capabilities.

```yaml
dependencies:
  flutter:
    sdk: flutter
  super_app_bridge:
    path: ../../packages/super_app_bridge
  super_app_common:
    path: ../../packages/super_app_common
  # Required for standalone mobile support:
  super_app_manager:
    path: ../../packages/super_app_manager
```

### Step 3: Implement `main.dart`
Your `main.dart` needs to handle initialization differently depending on the platform, but `super_app_bridge` makes this easy.

**Key Requirements:**
1. **Initialize ShellService**: Use `getShellService()`.
2. **Register Navigator Key**: (Critical for Standalone Mobile) Create a `GlobalKey<NavigatorState>` and set `ShellContext.navigatorKey`. This ensures native dialogs (like the QR Scanner) have a valid context.

**Template `main.dart`:**
```dart
import 'package:flutter/material.dart';
import 'package:super_app_bridge/super_app_bridge.dart';
import 'package:super_app_manager/super_app_manager.dart'; // Import Manager

// 1. Create a global navigator key
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 2. Register key so shell handlers can show UI when standalone
  ShellContext.navigatorKey = navigatorKey;

  // 3. Get the correct shell service (Web or Mobile)
  final shellService = getShellService();

  runApp(MyMiniApp(shellService: shellService));
}

class MyMiniApp extends StatefulWidget {
  final ShellService shellService;

  const MyMiniApp({super.key, required this.shellService});

  @override
  State<MyMiniApp> createState() => _MyMiniAppState();
}

class _MyMiniAppState extends State<MyMiniApp> {
  // 5. Lets the host app bar react to scrolling
  late final _scroll = ShellScrollReporter(widget.shellService);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey, // 4. Pass key to MaterialApp
      navigatorObservers: [_scroll],
      builder: (context, child) => _scroll.wrap(child!),
      home: HomeScreen(shellService: widget.shellService),
    );
  }
}
```

A Flutter web mini app draws into a canvas, so the host can't see it scroll. `ShellScrollReporter` reports the vertical offset of the visible page (re-checked after every push / pop) so the host's app bar knows when content is under it (`MiniAppBarDetails.isScrolled`). Without it the host falls back to estimating from touch movement. HTML mini apps need nothing — the host reads real page scrolling.

### Step 4: Using Features
Inside your screens, use `shellService` to request actions.

Every operation returns its result directly, or throws `ShellException`:

```dart
try {
  final base64Image = await shell.pickImage();
  final code = await shell.scanQr();
  final point = await shell.pickLocation();
  await shell.share('Hello', subject: 'Hi');
} on ShellException catch (e) {
  if (e.isCancelled) return;          // user dismissed the picker
  showError(e.code, e.message);       // permissionDenied, notSupported, failed, ...
}
```

`getShellService` also registers the service as `ShellService.instance`, so code that never received it — e.g. a feature package the app only calls into — can use it directly:

```dart
// anywhere, after getShellService() ran in main()
final shell = ShellService.instance;
final config = shell.config.value;          // or ValueListenableBuilder(valueListenable: shell.config, ...)
await shell.scanQr();

// Riverpod, without the app having to set it:
final shellServiceProvider = Provider<ShellService>((_) => ShellService.instance);
```

In tests, swap it with `ShellService.instance = FakeShell();`.

The mini app must declare each capability's permission (`camera`, `scan`, `location`, `fileSave`, `share`, `uri`, `drafts`, `outbox`, `auth`, `alarm`, `microphone`, `forms`) in its `MiniAppEntity.requiredPermissions`, otherwise the host answers `permissionDenied`. Device capabilities also ask the user the first time (`SuperAppPermissions.consent`); `auth` has its own consent sheet. `required_version` is enforced against the catalog `version` — an older listing is blocked with `UnauthorizedReason.version`.

The old `requestCamera()` / `events` style still works but is deprecated.

> **API key (deprecated).** Mini apps no longer need a key. The host shows the mini app on its first bridge call, which `getShellService()` makes on start. The key used to ship inside the mini app's public JavaScript, so it never protected anything; what restricts the bridge is the [origin policy](#-bridge-origin-policy). `getShellService(apiKey:)`, `getPlatformShellService()`, `shell.verify()` and the catalog's `api_key` still work. If a catalog entry still sets `api_key`, the mini app must send that key with `verify()` before it is shown. Keep passing the key and calling `verify()` until every host version your mini app runs in has been updated, because older hosts still require it.

### Step 5: Android/iOS Configuration
Since `super_app_manager` brings in native plugins (Camera, Location, etc.), you must configure your native project files even if you only write Dart code.

**iOS (`ios/Runner/Info.plist`)**:
Add permission descriptions:
```xml
<key>NSCameraUsageDescription</key>
<string>We need camera access for...</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>We need photo library access for...</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>We need location access for...</string>
<key>NSMicrophoneUsageDescription</key>
<string>We need the microphone for calls in mini apps</string>
```
In `ios/Podfile` `post_install`, enable `permission_handler` macros for camera and microphone (`PERMISSION_CAMERA=1`, `PERMISSION_MICROPHONE=1`). Without them, OS prompts for WebRTC never succeed.

For incoming VoIP: add `UIBackgroundModes` `voip`, `audio`, and `remote-notification`; add an entitlements file with `aps-environment` (`development` for Debug, `production` for Release); enable the Push Notifications capability. Call `SuperAppCalls.start()` in `main()`. Upload `SuperAppCalls.voipToken` to the gateway that sends PushKit / FCM. Android 14+ also needs the user to allow full-screen intents for lock-screen incoming.

*Note: Run `pod install` in `ios/` after adding dependencies.*

**Android (`android/app/src/main/AndroidManifest.xml`)**:
Ensure permissions are merged or added if necessary (usually handled by plugins automatically).

**Android Gradle (required for every app that depends on `super_app_manager`)** — Super App hosts and standalone mini apps.

Alarms use `flutter_local_notifications`, which tells AGP that the **application** module (`:app`) must enable core library desugaring. Enabling it only on this plugin is not enough; applying it too late (after `:app` is evaluated) breaks `packageRelease`.

Apply the plugin's script from the **project** `android/build.gradle.kts` (not `android/app/build.gradle.kts`), at the top, before other `subprojects` blocks:

```kotlin
findProject(":super_app_manager")?.let { manager ->
    apply(from = File(manager.projectDir, "host_desugaring.gradle"))
}
```

Groovy `android/build.gradle`:

```groovy
def superAppManager = findProject(":super_app_manager")
if (superAppManager != null) {
    apply from: new File(superAppManager.projectDir, "host_desugaring.gradle")
}
```

The script turns on `coreLibraryDesugaring`, Multidex, and `desugar_jdk_libs` when `com.android.application` is applied. Do not copy those flags into `:app` yourself.

If you skip this, `flutter build apk` fails with:
`Dependency ':flutter_local_notifications' requires core library desugaring to be enabled for :app.`

### Step 6: Pack an offline bundle

From the **host** (it already depends on `super_app_manager`). You need `dart run`;
`dart super_app_manager …` is not a command unless the package is globally activated.

```sh
dart run super_app_manager packmini path/to/my_new_mini_app
```

That prints the catalog `"offline"` JSON and SHA-256. Put the zip on https and
copy the JSON onto the mini app's catalog entry. Extra Flutter flags go after `--`
(`--no-tree-shake-icons`, `--wasm`). Full flags: [`packages/super_app_manager/README.md`](packages/super_app_manager/README.md#pack-an-offline-bundle).

---

## 🧩 Adding a Capability

A capability is one operation mini apps can ask the shell for. Adding one takes three steps:

**1. Define it** in `packages/super_app_common/lib/capabilities/capabilities.dart`:

```dart
static final pickContact = ShellCapability<void, String>(
  name: 'pickContact',          // wire name, unique
  permission: 'contacts',       // mini apps declare this in requiredPermissions
  encodeRequest: (_) => null,
  decodeRequest: (_) {},
  encodeResult: (phone) => phone,
  decodeResult: (json) => json as String,
);
```

Use small request/result classes with `toJson`/`fromJson` for anything structured (see `ShareRequest`). Send bytes as base64.

**2. Implement it** as a handler in `packages/super_app_manager/lib/src/capabilities/handlers/` and add it to `defaultCapabilityHandlers()`. For a capability that belongs to one super app or one mini app, see [App-specific capabilities](#app-specific-capabilities-no-package-changes) below.

```dart
class PickContactHandler extends CapabilityHandler<void, String> {
  const PickContactHandler();

  @override
  ShellCapability<void, String> get capability => Capabilities.pickContact;

  @override
  Future<String?> handle(ShellContext ctx, void request) async {
    // ctx.requireContext for UI; return null when the user cancels,
    // throw ShellException(ShellErrorCode.notSupported) when unavailable.
  }
}
```

**3. (Optional) add a shortcut** to `ShellOperations` in `packages/super_app_bridge/lib/src/shell_operations.dart`:

```dart
Future<String> pickContact() => invoke(Capabilities.pickContact, null);
```

That's it: the web bridge (`shellInvoke`), the standalone mobile shell, permission checks, error handling and `[miniapp:...]` debug logging all work without further changes. Add a codec round-trip case to `packages/super_app_manager/test/capability_registry_test.dart`.

> Old mini apps that still use the per-operation handlers (`openCamera`, `onShare`, ...) are served by `LegacyBridgeAdapter`, which runs on top of the same registry. New capabilities are only available through `shellInvoke`.

### App-specific capabilities (no package changes)

When a capability only makes sense for one super app, or for one mini app (loyalty points, a company-internal API, a device only one product has), keep it out of the packages. The host app registers it at startup, and the catalog decides which mini apps may call it.

**1. Share the contract.** The host and the mini app need the same `ShellCapability`: same `name`, `permission` and codecs. Put it in a small package both depend on, or keep an identical copy in each (it's only a name and JSON codecs). Prefix the name with your app or company: registering replaces any handler with the same name, including a built-in added later.

```dart
// loyalty_contract.dart (host and mini app)
final loyaltyPoints = ShellCapability<String, int>(
  name: 'acme.loyaltyPoints',
  permission: 'acme.loyalty',
  encodeRequest: (userId) => userId,
  decodeRequest: (json) => json as String,
  encodeResult: (points) => points,
  decodeResult: (json) => json as int,
);
```

**2. Implement and register it in the host app** (e.g. `apps/super_app_mobile`), before `runApp`:

```dart
class LoyaltyPointsHandler extends CapabilityHandler<String, int> {
  const LoyaltyPointsHandler();

  @override
  ShellCapability<String, int> get capability => loyaltyPoints;

  @override
  Future<int?> handle(ShellContext ctx, String userId) async {
    // ctx.miniApp is the calling mini app (verified by the host, not taken
    // from the request); ctx.config is its current AppConfig.
    // Throw ShellException(ShellErrorCode.failed, '...') for expected failures.
    return 120;
  }
}

void main() {
  CapabilityRegistry.instance.register(const LoyaltyPointsHandler());
  runApp(const MyApp());
}
```

**3. Grant it in the catalog.** Add the permission to the `requiredPermissions` of the mini apps that may use it. Every other mini app gets `permissionDenied`:

```dart
MiniAppEntity(id: 'loyalty', /* ... */ requiredPermissions: ['acme.loyalty']);
```

**4. Call it from the mini app**, and handle super apps that don't offer it:

```dart
try {
  final points = await getShellService().invoke(loyaltyPoints, userId);
} on ShellException catch (e) {
  if (e.code == ShellErrorCode.unknownCapability) {
    // This super app (or an older version) doesn't have it: hide the feature.
  } else if (e.code == ShellErrorCode.permissionDenied) {
    // The catalog entry doesn't declare 'acme.loyalty'.
  }
}
```

Notes:
- **Standalone runs:** a mini app running as a native app (`MobileShellService`) uses its own `CapabilityRegistry.instance`, not the host's. Register a handler in the mini app's `main` too (a fake is fine for development), or the call returns `unknownCapability`. Inside the Super App, including the web-server dev flow, the host's handler runs.
- **Web in a browser:** outside a host there is no shell, so the call fails like any other capability.
- **Tests:** dispatch through a registry built with only your handler, e.g. `CapabilityRegistry([const LoyaltyPointsHandler()]).dispatch({'op': 'acme.loyaltyPoints', 'payload': 'u1'}, const ShellContext())` (see `capability_registry_test.dart`).
- **Moving it into the packages later** (other super apps want it too): move the definition into `Capabilities` and the handler into `defaultCapabilityHandlers()`, keeping the same `name` and `permission` so existing mini apps keep working.

## ⏰ Alarms

Mini apps with the `alarm` permission ask the **host** to fire a notification (or a full-screen alarm on Android) at a time. The mini app never talks to the OS.

```dart
await shell.scheduleAlarm(
  at: DateTime.now().add(const Duration(minutes: 10)),
  title: 'Stand-up',
  route: '/meeting/42', // or url: 'https://meet.google.com/...', not both
);
```

Tap opens that mini app at `route`, or launches `url` (https meeting links are allowed). `javascript:` and other schemes are rejected. Call `SuperAppAlarms.start()` in the host's `main` (next to `SuperAppOutbox.start()`). On iOS, `AlarmStyle.alarm` is a time-sensitive notification (true clock-style ringing needs Apple's Critical Alerts entitlement). Logout cancels that user's alarms via `SuperAppHost.signOut`. Incoming **calls** are a different path (`SuperAppCalls` / CallKit), not alarms.

## 📞 Voice and video calls (WebRTC)

A VoIP mini app is a normal catalog entry that runs **WebRTC in the WebView while it is open**. Declare `microphone` (and `camera` for video). The host:

- forwards `getUserMedia` (`onPermissionRequest`) after catalog allow-list, user consent, and the OS prompt
- enables inline media playback
- keeps that WebView alive during a call when the mini app calls `shell.setCallActive(true)` (and `false` when it ends)

```dart
await shell.setCallActive(true);
// WebRTC getUserMedia / peer connection on this origin
await shell.setCallActive(false);
```

Needs https (or localhost). Iframes cannot capture. Closing the Super App still drops the call.

### Incoming lock-screen ringing

The OS call UI is **host-native**. A WebView cannot ring the lock screen.

- **iOS:** PushKit VoIP push → CallKit immediately (Apple kills apps that delay). Token is `SuperAppCalls.voipToken` / `voipTokenChanges`.
- **Android:** high-priority FCM data message → full-screen incoming UI + Telecom `ConnectionService`. From a native `FirebaseMessagingService` (Flutter may be dead): `IncomingCallNotifier.show(this, message.data)`. Once Dart is up: `SuperAppCalls.handlePush(data)`.

Push payload (flat keys, keep it small — PushKit is ~5 KB):

```json
{
  "miniAppId": "Dummy Mini App",
  "callId": "uuid-from-signaling",
  "callerName": "Amina",
  "handle": "+9647…",
  "hasVideo": "true",
  "route": "/call",
  "payload": "{\"room\":\"r1\"}"
}
```

Answer opens that mini app (`route` if set). The mini app reads the join data with `shell.takePendingCall()` and `shell.callActions`, then WebRTC + `setCallActive(true)`. Decline does not open it.

Foreground signaling (mini app already open) rings the same OS UI:

```dart
await shell.reportIncomingCall(
  callId: id,
  callerName: 'Amina',
  hasVideo: true,
  route: '/call',
  payload: {'room': 'r1'},
);
```

Host `main()`: `await SuperAppCalls.start(localizedName: 'Super App');` next to `SuperAppAlarms.start()`. Listen to `SuperAppCalls.actions` (Dummy Super App opens the mini app on `answered`). Logout ends native calls via `SuperAppHost.signOut`.

Hosts must enable **Push Notifications** (already in Dummy Super App entitlements) and create a **VoIP Services** certificate. `UIBackgroundModes` includes `voip` and `audio` because PushKit is registered. A production APNs environment is `aps-environment = production` (Release entitlements). PushKit does not run in the iOS Simulator; `reportIncomingCall` still rings CallKit there.

## 🏠 Home Screen shortcuts

The **host** pins a mini app to the phone Home Screen. Mini apps do not talk to the launcher (there is no `addToHomeScreen` capability in v1). From the mini app info sheet, **Add to Home Screen**:

- **Android 8+:** the system pin dialog. The icon is the mini app logo, or a letter avatar in `primaryColor`.
- **iOS:** Apple has no API for a separate Home Screen icon. The plugin adds a Home Screen quick action (long-press the Super App icon, up to four). Tapping it opens `superapp://s/<id>`.
- **macOS:** unsupported (no Home Screen). Native pin code lives in `super_app_manager` as a Flutter plugin (`android/` `ios/` `macos/`), not in the host app.

The shortcut opens `superapp://s/<miniAppId>` (`MiniAppDeepLink.shortcutHost`, never a mini-app route — those use host `m`). A cold start skips Super App Home and shows `LoadingMiniAppScreen` (logo and color), then `MiniAppHostScreen` full screen. Close / system back returns to Super App Home. Call `SuperAppShortcuts.start()` in the host's `main` (next to `SuperAppAlarms.start()`).

## 🖨 Printable forms

Mini apps can print documents (a leave request, a purchase order, a receipt) from templates a manager designs as HTML. The **host** fills the template, turns it into a PDF on the device and previews, prints or shares it, so printing works offline once the host has synced.

```dart
// Mini app (needs the `forms` permission)
final result = await shell.printForm('leave-request', data: {
  'employee_name': leave.employeeName,
  'leave_type': leave.typeCode,          // {{check leave_type "annual"}} → ☑
  'start_date': '2026-11-10',
});
// action: PrintFormAction.preview (default) | print | share | pdf (returns result.pdf)
```

Templates use `{{field}}` for the mini app's data, `{{@name}}` for **variables** a manager keeps once for every form (`{{@company_name}}`, `{{@logo}}` — an image variable prints as `<img>`, or as its data URL inside `src="…"`), and `{{check}}`, `{{#if}}`, `{{#each}}` helpers. Every document blocks scripts and network access. Full syntax, the library JSON your backend serves, and the `FormTemplateEditor` widget for admin apps: [`packages/super_app_forms/README.md`](packages/super_app_forms/README.md).

Host setup:

```dart
// main(): how to download the library from your backend
SuperAppForms.fetcher = ({required miniAppIds, revision}) async {
  final response = await api.get('/forms/library', query: {
    'miniAppIds': miniAppIds.join(','),
    if (revision != null) 'revision': revision,
  });
  if (response.statusCode == 304) return const FormLibraryFetch.unchanged();
  return FormLibraryFetch.updated(FormLibrary.fromJson(response.data));
};

// after loading the catalog: keep the forms of the mini apps this user can open
unawaited(SuperAppForms.sync(catalog.map((app) => app.id)));
```

A mini app only ever prints **its own** templates: the handler looks them up by the host-verified caller, not by anything in the request. A template that isn't stored yet is fetched once on demand when online. Replace the preview with `SuperAppManagerUi(formPreview: ...)`. Templates are host-wide, not per user, so `SuperAppHost.signOut` keeps them; call `SuperAppForms.clear()` to drop them.

## 📝 Drafts

Mini apps keep unfinished work (forms, messages, carts) in the **host**, not in WebView storage — which is shared by every mini app on the same origin, can be evicted by iOS, and differs between web and standalone runs.

Drafts are scoped to **user × mini app × service × id**. The host derives the user (from `AppConfig.userId`) and the mini app (the verified one calling), never from the request, so a mini app can't read another app's or another user's drafts.

**Mini app** (needs the `drafts` permission):

```dart
final booking = ShellService.instance.drafts('booking');

await booking.save('trip-1', form.toJson(), title: 'Trip to Istanbul');   // create / replace
final draft = await booking.get('trip-1');      // Draft? — data, title, schemaVersion, updatedAt
final drafts = await booking.list();             // newest first, without data
await booking.delete('trip-1');                  // after a successful submit
await booking.clear();

final everything = await ShellService.instance.listAllDrafts(); // every service
```

- Autosave with a debounce (~600 ms) while the user types; delete on submit.
- `ttl:` expires a draft automatically; bump `schemaVersion:` when the shape of `data` changes and migrate / drop old drafts on `get`.
- Keep files out of drafts: save them with `saveFile` and store the file name.

**Host** — SQLite by default (`super_app_drafts.db`), configurable:

```dart
SuperAppDrafts.storage = MyEncryptedDraftStorage();   // implement DraftStorage
SuperAppDrafts.limits = const DraftLimits(maxDraftBytes: 256 * 1024, maxDraftsPerMiniApp: 100);

await SuperAppDrafts.storage.clear(miniAppId: app.id);   // when a mini app is removed
```

Logout is `SuperAppHost.signOut` (see [Sign-out](#sign-out)).

Defaults: 512 KB per draft, 200 drafts per user per mini app, 128-char `service` / `id`. Violations reach the mini app as `ShellException(failed)`.

---

## 📴 Offline Mini Apps

Three pieces, usable separately: **offline bundles** so a mini app opens without a network, **online status** pushed to mini apps, and an **outbox** that sends requests once the device is back online.

### Offline bundles

Give the catalog entry an `offline` bundle — a zip of the web build with `index.html` at its root:

```json
"offline": {"url": "https://cdn.example.com/events-1.4.0.zip", "version": "1.4.0", "sha256": "635f7b…"}
```

Build one from the host (or any project that depends on `super_app_manager`):

```sh
dart run super_app_manager packmini path/to/mini_app
dart run super_app_manager packmini path/to/mini_app -- --no-tree-shake-icons
dart run super_app_manager packmini path/to/mini_app --serve 8099
```

The command is `dart run super_app_manager packmini`. It runs `flutter build web --no-web-resources-cdn` (CanvasKit is bundled, not fetched from a CDN), zips `build/web` with `index.html` at the root, and prints the SHA-256 plus the entry above. `--bundle-version` overrides the default (pubspec version + git short sha). Extra Flutter flags go after `--`. Env aliases: `VERSION`, `BUILD_ARGS`, `SERVE`.

In this repo, `melos run pack:mini` (or `tool/pack_mini_app.sh`) wraps the same CLI for `apps/camera_mini_app`. That mini app needs `--no-tree-shake-icons` because the iconsax font can't be subset.

**WebAssembly**: pass `--wasm` after `--` (or set `BUILD_ARGS=--wasm`). The bundle then contains a WebAssembly build and a JavaScript fallback. Android WebViews with Chrome 119 or newer should run WebAssembly (the test emulator has Chrome 113, which falls back to JavaScript). iOS runs JavaScript unless the mini app opts WebKit in with `wasmAllowList: {webkit: true}` in a custom `web/flutter_bootstrap.js`; that's tested on iOS 26.5. Don't use `flutter run --wasm` with the default bootstrap: its debug build has no JavaScript fallback, so iOS and older Android WebViews fail to load it. Details are in [`docs/MINI_APP_AI_CONTEXT.md`](docs/MINI_APP_AI_CONTEXT.md#webassembly-builds).

What the host does when the mini app opens:

| Installed bundle | Online | Loads from |
|---|---|---|
| any | yes | the mini app's `url`; a missing or older bundle is installed in the background for next time |
| any | no | disk (the newest installed version) |
| none | no | nothing (the usual error screen) |

To open online from disk too, set `SuperAppOffline.openInstalled`: it is asked about the installed copy, and answers whether that copy may still run against today's servers. The mini app then starts with no download, the newer version is installed behind it, and a copy that does not start is replaced by the `url`. Details: [`docs/MINI_APP_AI_CONTEXT.md`](docs/MINI_APP_AI_CONTEXT.md#5-which-source-the-host-loads).

Call `SuperAppOffline.preload(catalog)` after fetching the catalog so mini apps work offline before their first launch.

- Installs download over https (http only in debug), verify the SHA-256, reject zips with paths escaping the bundle, and only become visible once fully extracted. The previous version is kept; older ones are deleted.
- Each mini app gets its own origin, so storage stays separate: `miniapp://<key>/` on iOS (`WKURLSchemeHandler`), and `https://<key>.miniapp.internal/` on Android (intercepted; Android gives custom schemes an opaque origin, which breaks `fetch` and storage). Links within the bundle stay in the mini app; path routes fall back to `index.html`.
- On iOS the host also injects a small `fetch` wrapper: WebKit gives custom-scheme responses no status or headers, which Flutter's engine treats as a failed CanvasKit download.
- The bundle must not need the network to start. Roboto is bundled, but Flutter fetches fallback fonts for other scripts (Arabic, CJK, emoji) from Google's CDN: declare fonts covering the languages you show as assets. Call APIs through the outbox or with your own offline handling.

### Online status

`AppConfig.isOnline` is pushed to mini apps whenever connectivity changes (`connectivity_plus`; a connection doesn't guarantee your server is reachable).

```dart
final shell = ShellService.instance;
shell.isOnline;                          // current value
shell.config.addListener(() => setState(() {}));   // react to changes
```

On the host: `SuperAppConnectivity.isOnline` (a `ValueListenable<bool>`); `SuperAppConnectivity.debugSetOnline(false)` simulates offline.

### Outbox

For requests that must eventually reach the server (feedback, likes, form submits). The host sends them right away when it can, otherwise when the device reconnects or the app next starts — even if the mini app was closed.

**Mini app** (needs the `outbox` permission):

```dart
final item = await shell.enqueueRequest(OutboxRequest(
  url: 'https://api.events.example.com/feedback',
  headers: {'content-type': 'application/json', 'authorization': 'Bearer $token'},
  body: jsonEncode({'text': text}),
  service: 'feedback',           // same-service requests are sent in order
  id: 'feedback-$draftId',       // optional; reusing a pending id replaces it
));

shell.outboxChanges.listen((item) => …);       // sent / failed while open
final items = await shell.listOutbox(service: 'feedback');   // incl. results
await shell.removeOutboxItem(item.id);         // cancel, or clear a result
await shell.flushOutbox();                     // retry now, ignoring backoff
```

- Each request carries an `Idempotency-Key` header (its id) unless you set one, so the server can drop duplicates when a response was lost and the request is retried.
- 2xx → `sent`. 408, 429 and 5xx (and network errors) are retried with exponential backoff from 5 s up to 1 h, honoring `Retry-After`, up to 8 attempts. Other 4xx → `failed` immediately (e.g. an expired token: queue it again with a new one).
- Results stay listable for 7 days, then are deleted.

**Host**:

```dart
SuperAppOutbox.start();   // in main(): replays what's left from the last run
SuperAppOutbox.allowUrl = (app, url) =>
    SuperAppOutbox.sameHostAsMiniApp(app, url) || url.host == 'api.example.com';
```

Logout is `SuperAppHost.signOut` (see [Sign-out](#sign-out)).

By default a mini app may only queue requests to its own host and subdomains. Requests are stored in SQLite (`super_app_outbox.db`) including headers — implement `OutboxStorage` to encrypt them. Limits (`OutboxLimits`): 1 MB body, 500 pending per user per mini app. Requests go out while the app is running; there's no background task scheduling.

---

## 🔐 Sign-in (SSO)

The user signs in once, to the Super App. Mini apps never show a login screen. The first time a mini app asks, the user sees a consent sheet ("Events wants to sign you in: your account ID, your name and photo · Allow"). After that, sign-in is silent.

**Mini app:**

```dart
// Recommended when you have a backend: a one-time code it redeems
// server-to-server with the identity provider (OAuth code flow + PKCE).
// 1. Your backend starts the login: it creates and keeps a PKCE verifier
//    and a nonce, and returns the S256 challenge, the nonce and a login id.
final start = await myApi.post('/auth/super-app/start');
// 2. The shell gets a code bound to that challenge and nonce.
final code = await shell.authorize(
  scopes: ['profile'],
  codeChallenge: start.codeChallenge,
  nonce: start.nonce,
);
// 3. Your backend redeems it with the verifier and checks the ID token's
//    nonce. On any failure, start again from step 1; never reuse a code.
await myApi.post('/auth/super-app/complete',
    body: {'loginId': start.loginId, 'code': code.code});

// No backend: a short-lived token for your own API.
final token = await shell.getAccessToken(scopes: ['profile']);
http.get(uri, headers: token.authorizationHeader);

shell.sessionChanges.listen((userId) => signOutLocally()); // null = signed out
```

`codeChallenge` and `nonce` are required for `authorize`. The code is bound to them, so it can only be redeemed with the verifier your backend kept: a leaked code, or one submitted to your backend from another browser, is useless. Never create the verifier in the mini app's frontend.

Errors (`ShellException`): `cancelled` (the user declined), `unauthenticated` (nobody is signed in to the Super App), `permissionDenied` (missing `auth` permission, or a scope that isn't in `auth_scopes`), `invalidRequest` (`authorize` without a 43-character S256 `codeChallenge` or a 16 to 128 character URL-safe `nonce`), `notSupported` (outside the Super App, or the host has no provider). Outside the Super App (`shell.isInSuperApp == false`), use your own login redirect against the same identity provider. If the browser already has a session there, the user still isn't asked to sign in again.

**Host:**

```dart
SuperAppAuth.provider = MyIdpAuthProvider();   // implements SuperAppAuthProvider
// catalog entry: "required_permissions": [..., "auth"], "auth_scopes": ["profile", "phone"]
```

- `SuperAppAuthProvider.authorize(grant)` / `accessToken(grant)` get credentials for `grant.miniApp`, `grant.userId` and `grant.scopes` from your identity provider, using the host's own session. `authorize` must send `grant.codeChallenge` (with `code_challenge_method=S256`) and `grant.nonce` so the identity provider binds the code to them. Typically that's an authorization code for the mini app's OAuth client, and OAuth token exchange (RFC 8693) for an access token whose audience is the mini app's API. The demo host uses `DemoAuthProvider`, which issues random strings that no backend accepts.
- Consent is remembered per user, mini app and scope in `SuperAppAuth.consent` (SQLite by default). Revoke it from your settings with `SuperAppAuth.consent.revoke(userId, miniAppId: id)`. Replace the sheet with `SuperAppManagerUi(authConsent: ...)`, and label custom scopes by overriding `authScopeLabel` in `SuperAppManagerStrings`. Device capabilities (`camera`, `scan`, `location`, `fileSave`, `share`, `uri`, `alarm`, `microphone`) use `SuperAppPermissions.consent` the same way (`permissionConsent:` to replace the sheet).
- Access tokens are cached until a minute before they expire (`SuperAppAuth.refreshMargin`). Codes are never cached.

`AppConfig.exchangeToken` is deprecated. It's the user's full session token, sent to every mini app. It still works so existing mini apps keep running, but new mini apps should use `authorize` / `getAccessToken`.

---

## 💳 Payments

`packages/super_app_payments` lets a mini app ask the shell to pay an order its backend created: `await shell.requestPayment(paymentId)`. The host calls `SuperAppPayments.install(provider: ...)`. Whether the money goes to the merchant's own gateway account or to the platform's is a setting per merchant in the payments backend. See its [README](packages/super_app_payments/README.md) and the test backend in [`tool/test_backends/payments_server`](tool/test_backends/payments_server).

### Sandbox accounts

Shared test accounts that ZainCash and Qi publish in their own docs. No real money moves. Never add real credentials to this repo.

Run with `PAYMENTS=zaincash`, `PAYMENTS=qicard` or `PAYMENTS=all` before `tool/dev_mini_app.sh`. `PAYMENTS=1` uses a fake gateway that needs no account.

**ZainCash** ([source](https://docs.zaincash.iq), Test Credentials)

| Merchant | |
|---|---|
| Base URL | `https://pg-api-uat.zaincash.iq` |
| MSISDN | `9647829744545` |
| Client ID | `758055f4a8044779a35f6ceb69f858b3` |
| Client secret | `bibLCGTxVAig5To3OLLKPJQMlRR7Pefp` |

| Customer wallet (PIN `1111`, OTP `111111`) | Our test on 23 Dec 2026 |
|---|---|
| `9647829744464` | Paid |
| `9647829744474` | Not tried |
| `9647829744432` | Failed with `ZC-7354` |
| `9647802999569` | "Request Already In Progress" |

Everyone shares these wallets, so try another when one fails.

**QiCard** ([source](https://developers-gate.qi.iq/docs/api-auth/sandbox-test))

| Merchant | |
|---|---|
| Base URL | `https://uat-sandbox-3ds-api.qi.iq` (API under `/api/v1`) |
| Username | `paymentgatewaytest` |
| Password | `WHaNFE5C3qlChqNbAzH4` |
| Terminal ID (`X-Terminal-Id`) | `237984` |

| Test card (3-D Secure code `123123`) | Number | Expiry | CVV |
|---|---|---|---|
| Web payments (what we use) | `5213720304238582` | `01/32` | `642` |
| Mobile SDK payments | `5213720304238574` | `01/30` | `123` |

The test server reads the merchant logins from `zaincash-uat.env` and `qicard-uat.env` in `tool/test_backends/payments_server`.

---

## 🚪 Sign-out

<a id="sign-out"></a>

When the Super App user signs out or switches accounts, call this **once**, then update `AppConfig.userId`:

```dart
await SuperAppHost.signOut(user.id);
config = config.copyWith(userId: ''); // or the next account
```

That drops, for that user only:

- parked WebViews (`SuperAppKeepAlive`) and live-call holds
- cached SSO tokens
- auth consent and device-capability consent
- drafts and outbox items
- scheduled alarms (OS notifications are cancelled, not just the rows)

Open mini apps then get `SessionChangedEvent`. The demo host does this in `AppConfigNotifier.setUser`.

Revoke **one mini app** from Settings without signing the user out:

```dart
await SuperAppAuth.consent.revoke(userId, miniAppId: id);
await SuperAppPermissions.consent.revoke(userId, miniAppId: id);
```

---

## 🔗 Deep Links into Mini Apps

Link format: `superapp://m/<miniAppId>/<route>?<query>#<fragment>`, e.g. `superapp://m/dev-mini-app/settings?tab=privacy`. `MiniAppDeepLink.parse` also accepts `https://<host>/m/<id>/...` for hosts you pass in `hosts` (universal links / app links).

**Host** (`apps/super_app_mobile/lib/features/deep_links/deep_link_handler.dart`):

- Listens to `app_links` (cold start and while running). Flutter's own deep linking is turned off (`FlutterDeepLinkingEnabled` in `Info.plist`, `flutter_deeplinking_enabled` in `AndroidManifest.xml`) so the router doesn't also handle the link.
- If the mini app is already open, `MiniAppHostScreen.navigate(id, route)` delivers the route without reloading. If the mini app doesn't handle it (returns `false`), or another mini app is open, the host returns to the first route and opens `MiniAppHostScreen(miniApp:, initialRoute: route)`.
- Unknown ids show a snackbar.

Routes are validated with `MiniAppDeepLink.normalizeRoute`. A route must be an in-app path starting with a single `/`, with no scheme or host, no backslashes or control characters, and at most 2048 characters. A link can never change which URL the WebView loads.

**Mini app**:

```dart
MaterialApp(
  initialRoute: shellService.launchRoute,          // null when not launched from a link
  onGenerateRoute: (s) => switch (Uri.parse(s.name ?? '/').path) {
    '/settings' => MaterialPageRoute(settings: s, builder: (_) => const SettingsScreen()),
    _ => null,
  },
);

shellService.events.listen((e) {
  if (e is NavigateEvent) navigatorKey.currentState?.pushNamed(e.route);
});
```

`launchRoute` is read synchronously from `window.superAppHost`, which the host sets before any page script runs. Treat the route like user input: it contains whatever the link contained, including the query.

### Several super apps on one device

Each super app built on this package must use its own scheme. On Android, two apps claiming the same scheme get an "Open with…" chooser; on iOS, the link goes to whichever app the system picks. Configure the host once in `main()`:

```dart
SuperAppHost.id = (await PackageInfo.fromPlatform()).packageName; // e.g. com.acme.bank
SuperAppHost.deepLinkScheme = 'acmebank';           // acmebank://m/<id>/<route>
SuperAppHost.deepLinkHosts = {'acmebank.com'};      // optional verified https links
```

The same scheme is set natively:
- iOS: `DEEP_LINK_SCHEME` in `ios/Flutter/Debug.xcconfig` and `Release.xcconfig`, used by `CFBundleURLTypes` in `Info.plist`.
- Android: `manifestPlaceholders["deepLinkScheme"]` in `android/app/build.gradle.kts`, used by the intent filters (`host="m"` for mini-app routes, `host="s"` for Home Screen shortcuts) in `AndroidManifest.xml`.

For links shared publicly (SMS, email, web), prefer `https://<your domain>/m/<id>/...` as Universal Links (`apple-app-site-association`) and verified App Links (`assetlinks.json`). The domain proves which app owns the link, so it can't collide.

Mini apps see the host as `ShellService.hostId` (from `window.superAppHost.host`). It's useful when one mini app runs inside several super apps. Everything else (offline bundles, drafts, outbox, WebView storage) is already per app, because each app has its own sandbox.

---

## ♻️ Keeping Closed Mini Apps Warm

Starting a Flutter web mini app in a WebView takes 0.5–5 s, mostly engine start-up. So when the user closes a mini app, `MiniAppHostScreen` parks its WebView (`InAppWebViewKeepAlive`) instead of destroying it. Reopening it within the keep-alive time reattaches the same page in a few milliseconds: no reload, and no verifying overlay.

```dart
SuperAppKeepAlive.duration = const Duration(minutes: 3); // default; Duration.zero turns it off
SuperAppKeepAlive.maxEntries = 3;                        // default; the oldest is destroyed first
SuperAppKeepAlive.clear();                               // destroy all parked WebViews (or one: miniAppId:)
```

A parked WebView is destroyed when its time runs out, when more than `maxEntries` are parked, on memory pressure, when its web content process crashes, or when the catalog entry changes (e.g. a new version). `MiniAppHostScreen` also destroys parked sessions when `config.userId` changes. Host logout uses `SuperAppHost.signOut` (see [Sign-out](#sign-out)).

**Mini app side.** It gets `onVisibilityChanged(false)` when parked and `onVisibilityChanged(true)` when reopened, after a fresh `onConfigChanged`. A deep link to a parked mini app arrives as `NavigateEvent`, like when it's open; opened from the catalog, it stays where the user left it. On Android, the WebView's timers are also paused while parked.

```dart
shellService.visibilityChanges.listen((visible) => visible ? resume() : pause());
```

While parked, capabilities that show UI (pickers, scanner, consent, save file) fail, because there's no screen to show them on.

---

## 🗺️ Location Picker

`shell.pickLocation()` shows an OpenStreetMap map (`flutter_map`). No key or native setup is needed. In the host's `main()`:

```dart
SuperAppMap.userAgent = 'com.acmebank.superapp'; // null uses SuperAppHost.id
SuperAppMap.tileUrl = 'https://tiles.example.com/{z}/{x}/{y}.png';
SuperAppMap.attribution = '© My provider © OpenStreetMap contributors';
```

The default tiles come from OpenStreetMap's own volunteer-run server. Read its [tile policy](https://operations.osmfoundation.org/policies/tiles/) and use a provider or your own tile server for a published app.

---

## 🔒 Bridge Origin Policy

Bridge handlers only answer the mini app's own page. `MiniAppHostScreen` sets `javaScriptHandlersForMainFrameOnly` and `javaScriptHandlersOriginAllowList` (from `flutter_inappwebview` 6.2.0-beta.3), and every handler also checks `BridgeOriginPolicy.allows`. Calls from iframes or from other origins (e.g. after a redirect) throw `Bridge access denied`. The Dart check is required because iOS ignores `javaScriptHandlersForMainFrameOnly` in this beta.

Allowed origins are the mini app's `url` and, for offline bundles, the local bundle origin (`miniapp://<key>` on iOS, `https://<key>.miniapp.internal` on Android).

Pushes from the host (config, events, call actions) check the page's origin too, inside the page, so a page that navigated elsewhere never receives them.

Also enforced:

- Release builds only open mini apps whose `url` is https, and don't allow plain http at all. Debug builds do, for dev servers.
- `launchUri` opens web, phone, mail, SMS and map links. Links to other apps or mini apps ask the user first. `javascript:`, `data:`, `file:`, `content:` and `intent:` are refused.

---

## 🎨 Custom Screens, Dialogs & Sheets

Any UI `super_app_manager` shows can be replaced by providing a `SuperAppManagerUi`. Builders you leave `null` keep the built-in UI. Put the scope above your navigator (e.g. `MaterialApp.builder`) to apply it everywhere, or around a single `MiniAppHostScreen`.

```dart
SuperAppManagerUiScope(
  ui: SuperAppManagerUi(
    // In-place screens
    appBar: (context, bar) => MyBar(bar.miniApp, onInfo: bar.showInfo, onClose: bar.close),
    loading: (context, app) => MyLoading(app),
    verifying: (context, app) => const MySpinner(),
    error: (context, e) => MyError(e.message, onRetry: e.retry),
    unauthorized: (context, u) => MyBlocked(u.reason, onClose: u.close),

    // Prompts: present however you like and resolve with the result
    externalLink: (context, app, uri) async => await showMyConfirm(context, uri) ?? false,
    saveFile: (context, file) async {
      final name = await showMyRenameSheet(context, file.suggestedFileName);
      if (name == null) return false;          // cancelled
      await file.save(name);                   // built-in saving
      return true;
    },
    scanQr: (context) => Navigator.push<String>(context, MaterialPageRoute(builder: (_) => MyScanner())),
    pickLocation: (context) => showMyMapPicker(context),     // Future<GeoPoint?>
    miniAppInfo: (context, info) => showMyAboutSheet(context, info.miniApp),
  ),
  child: ...,
)
```

| Builder | Shown when | Gets |
|---|---|---|
| `appBar` | `HostScreenType.embedded` | `miniApp`, `isScrolled`, `showInfo`, `reload`, `close` |
| `loading` / `verifying` | page is loading / loaded, waiting for the mini app's first bridge call | `miniApp` |
| `error` | page failed to load | `miniApp`, `message`, `retry` |
| `unauthorized` | unsupported version, or a wrong key when the catalog still sets the deprecated `api_key` | `miniApp`, `reason`, `close` |
| `externalLink` | a link would leave the mini app | `miniApp`, `uri` → `bool` |
| `saveFile` | `shell.saveFile` | `suggestedFileName`, `bytes`, `save()` → `bool` |
| `scanQr` | `shell.scanQr` | → `String?` |
| `pickLocation` | `shell.pickLocation` | → `GeoPoint?` |
| `miniAppInfo` | "About app" | `miniApp`, `reload` |
| `authConsent` | first SSO for this mini app | `miniApp`, `scopes` → `bool` |
| `permissionConsent` | first use of a device capability | `miniApp`, `permission` → `bool` |
| `sendReport` | "Send report" on the error / unauthorized screens | `miniApp`, `kind`, `message`, `reason` |

The built-in error and unauthorized screens always show "Send report". The default shares the diagnostic text; set `sendReport` to post it to your backend and resolve `true`. `false` (or a throw) shows a "couldn't send" message.

Returning `null` / `false` from a prompt reaches the mini app as `ShellException(cancelled)`.

> `MiniAppHostScreen(loadingScreenBuilder:, errorScreenBuilder:, unauthorizedScreenBuilder:, appBarBuilder:)` are deprecated. They still work and take precedence over the scope.

## 🌐 Translating Shell UI

Every string `super_app_manager` shows (loading / error screens, save sheet, scanner, location picker, external-link dialog, ...) comes from `SuperAppManagerStrings`. English and Arabic are built in.

Register the delegate in the host (and in standalone mini apps):

```dart
MaterialApp(
  localizationsDelegates: [
    const SuperAppManagerLocalizations(),
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: const [Locale('ar'), Locale('en')],
)
```

**Adding a language** needs no package change. Extend a built-in class, so anything you don't translate yet falls back to it, and pass it in `locales`:

```dart
class TurkishStrings extends SuperAppManagerStringsEn {
  const TurkishStrings();
  @override String get cancel => 'İptal';
  @override String get proceed => 'Devam et';
  @override String externalLinkTitle(String appName) => '$appName uygulamasından çıkılıyor';
}

const SuperAppManagerLocalizations(
  locales: {'tr': TurkishStrings()},   // 'pt_BR'-style tags also work and win over 'pt'
)
// + add Locale('tr') to supportedLocales
```

**Changing a built-in string** works the same way: `locales: {'ar': MyArabic()}` with `class MyArabic extends SuperAppManagerStringsAr`.

Locales with no match use `fallback` (default `'en'`). Without the delegate, widgets still get the built-in English or Arabic strings.

## 🚀 Developing a Mini App

There are two modes. Use **standalone native** for day-to-day UI and feature work, and **integration** only to check the real bridge (origin checks, config push, permissions, deep links) inside the host.

**Mode 1: Standalone native (no host)**

The mini app runs as a normal Flutter app on a simulator/device. `MobileShellService` runs the `CapabilityRegistry` handlers in-process, so camera, scanner, location, share etc. are real, and hot reload works as usual.

1. Copy the dev config once: `cp apps/camera_mini_app/dev_config.example.json apps/camera_mini_app/dev_config.json` (gitignored; `DEV_EXCHANGE_TOKEN` only matters for mini apps that still read the deprecated `exchangeToken`).
2. `cd apps/camera_mini_app && flutter run --dart-define-from-file=dev_config.json`
   (VS Code: "camera app (native, dev config)").
3. In debug mode a floating panel (bottom right) toggles theme and EN/AR, simulating a host config push.

Supported keys: `DEV_USER_ID`, `DEV_THEME`, `DEV_LOCALE`, `DEV_API_ENDPOINT`, `DEV_EXCHANGE_TOKEN`. Missing keys fall back to defaults (locale falls back to the device locale).

**Mode 2: Integration (mini app inside the host, one command)**

```sh
melos run dev:host
# or: tool/dev_mini_app.sh [mini_app_dir] [port]   (defaults: apps/camera_mini_app 55414)
# pick the host device with HOST_DEVICE=<device id>
```

This serves the mini app with `flutter run -d web-server` in the background (log: `/tmp/miniapp-dev.log`), waits until it is up, then runs the host with `--dart-define=DEV_MINI_APP_URL=http://localhost:<port>`. The host shows a **"Dev mini app"** card first in the list. Quitting the host stops the web server.

On Android, the script runs `adb reverse tcp:<port> tcp:<port>` so the device loads the mini app from `localhost` too (the VS Code launch config runs the same thing as a pre-launch task). Prefer this over `10.0.2.2` or a LAN IP: over http only `localhost` is a secure context, and the emulator's `10.0.2.2` route is very slow for a debug build's ~1,000 module requests. If you connect a device after launching, run `adb reverse tcp:55414 tcp:55414` yourself.
- Android emulators need real resources for debug mini apps: give the AVD at least 4 cores and 4 GB of RAM (AVD defaults like 1 core / 1.5 GB leave the WebView stuck on "DDC is about to load").
- Debug hosts give the WebView a stand-in `navigator.permissions` (Android WebView has none). Without it, debug mini apps crash before `main` in plugins like `geolocator_web`.

- The host runs in the foreground, so `r` / `R` work for it.
- Reload the mini app with `kill -USR1 $(cat /tmp/miniapp-dev.pid)` (hot reload) or `-USR2` (hot restart). If the WebView doesn't pick up the change, close and reopen the mini app card.
- VS Code alternative: the **"Mini app + Host"** compound launches both as separate debug sessions. Saving a mini app file hot-reloads it inside the host, keeping state.
- Hot reload and restart only reach the page that connected to the dev server **last**. Keep the Super App's WebView as the only page: don't open `localhost:<port>` in a browser (the launch config opens a static file for this reason), and reopen the Dev mini app card if you did. Dev-server mini apps are never kept alive, so closing the card drops its page.
- `flutter run -d web-server` doesn't deliver the rebuild that follows a hot reload; `getShellService()` does it in debug builds, so the change shows without a restart.
Debug builds log every bridge call and the mini app's console as `[miniapp:<name>]` lines, and the WebView is inspectable from Safari (iOS) / `chrome://inspect` (Android).

## 📦 Workspace Management (Melos)
This repo is configured as a Melos workspace.
- **Link Dependencies**: `melos bootstrap` (Links all local packages).
- **Format All**: `melos run format`.
- **Analyze All**: `melos run analyze`.
- **Pack mini app**: `melos run pack:mini` — wrapper around `dart run super_app_manager packmini` for `apps/camera_mini_app`. In a consuming host, run the `dart run` command directly.
