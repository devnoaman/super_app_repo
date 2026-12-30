# Mini App AI Context

Reference for AI agents (and people) building a mini app for this Super App, or wiring one into a host. It covers what a mini app is, the contract it must follow, every way it can be hosted, how to bundle it, and the rules that commonly break it. Treat it as the source of truth together with the code paths it cites; `ReadMe.md` has the longer human-oriented guide.

---

## 1. Mental model

- **Super App (host)**: a Flutter mobile app (`apps/super_app_mobile`) that lists mini apps from a **catalog** and opens each one in a WebView (`MiniAppHostScreen`, `flutter_inappwebview`).
- **Mini app**: a web app (usually Flutter web, e.g. `apps/camera_mini_app`; any HTML/JS app also works) that talks to the host through a JavaScript **bridge**. It never uses native plugins directly; it asks the host for **capabilities** (camera, QR, location, share, files, drafts, outbox, sign-in, alarms).
- **Packages**
  - `packages/super_app_common`: shared contract. `Capabilities`, `ShellCapability`, `ShellEnvelope`, `ShellException` / `ShellErrorCode`, `ShellEvent`s, `AppConfig`, `EventsHandler` (wire names). No Flutter UI.
  - `packages/super_app_bridge`: what mini apps import. `getShellService()` returns `WebShellService` on web (bridge) or `MobileShellService` on iOS/Android (standalone, runs handlers in-process). Typed shortcuts live in `ShellOperations` (`lib/src/shell_operations.dart`).
  - `packages/super_app_manager`: the host side. `MiniAppEntity` (catalog entry), `MiniAppHostScreen`, `CapabilityRegistry` + handlers, offline bundles, drafts, outbox, SSO, deep links, origin policy, overridable UI and strings. Host logout is `SuperAppHost.signOut(userId)`. Pack a bundle from a host with `dart run super_app_manager packmini`.

Data flow for a capability call:

```
mini app: await shell.scanQr()
  → JS: flutter_inappwebview.callHandler('shellInvoke', '{"op":"scanQr","payload":null}')
  → host: origin check → catalog allow-list (`requiredPermissions`) → user consent (`SuperAppPermissions`) → ScanQrHandler
  → host returns '{"ok":true,"data":"<qr text>"}'  (or {"ok":false,"code":"cancelled",...})
  → mini app: returns the String, or throws ShellException(code)
```

---

## 2. Ways to run a mini app

| # | Mode | Where it loads from | Bridge | Use it for |
|---|---|---|---|---|
| A | **Live URL** | catalog `url` (https), e.g. Firebase Hosting | WebView bridge | Normal production hosting |
| B | **Offline bundle** | a zip installed on the device, served from a per-app local origin | WebView bridge | Opening without a network; fast startup; pinned versions |
| C | **Dev URL** | `flutter run -d web-server` on the dev machine (`DEV_MINI_APP_URL`) | WebView bridge | Integration testing inside the host |
| D | **Standalone native** | the mini app compiled as an iOS/Android app | none (`MobileShellService`, handlers in-process) | Day-to-day UI work with hot reload |
| E | **Plain browser** | any browser tab | none (`ShellRuntime.browser`) | Previews; every capability throws `notSupported` |

A and B are combined: a catalog entry has a `url` and may also have an `offline` bundle. The host decides which to load (section 5).

### 2A. Live URL hosting

Requirements for the page at `url`:

- **https**. Release hosts refuse an http `url`; debug hosts allow it for local dev.
- **Same origin for the whole session.** The bridge only answers the origin of `url` (scheme + host + port), in the main frame. A redirect to another host (e.g. `example.com` → `www.example.com`, or a login page on another domain) makes every call fail with `Bridge access denied`. Put the final origin in the catalog.
- **No bridge calls from iframes.** Iframes are always refused.
- Build: `flutter build web --release` (add `--base-href /<path>/` if it isn't served at the root). Flutter web defaults to hash routing (`/#/settings`), which needs no server rewrites. If you use `usePathUrlStrategy()`, configure the server to rewrite unknown paths to `index.html`.
- Links that leave the mini app's origin are intercepted. The host asks the user before opening them externally (`externalLink` prompt).
- **Caching:** the WebView follows the server's HTTP cache headers. Mini apps on `localhost`, `127.0.0.1` or `10.0.2.2` (dev servers) skip the cache. Flutter's file names aren't content-hashed, so send `Cache-Control: no-cache` (with an `ETag`) for `index.html`, `flutter_bootstrap.js`, `main.dart.js` / `main.dart.wasm` and `assets/`. The WebView then revalidates them cheaply (304) and never mixes two releases. The CanvasKit files can be cached for a long time, because their path includes the engine revision. With `max-age=3600`, as Firebase Hosting sends by default, users can run an hour-old build after a deploy.
- **Startup cost:** the host shows the mini app on its first bridge call, which a Flutter web mini app makes after the engine starts. Most of the wait is Flutter's own startup: downloading and compiling CanvasKit (about 6 MB) and parsing `main.dart.js` (2–3 MB). To keep it short: ship an offline bundle (no downloads), keep `main.dart.js` small (deferred imports for big features), and consider `--wasm` (section "WebAssembly builds"). In debug builds, the host prints `[miniapp:<name>] +<ms>` timings from opening to `shown`.

### 2B. Offline bundle

A zip of the web build with `index.html` at its root, declared in the catalog:

```json
"offline": {"url": "https://cdn.example.com/events-1.4.0.zip", "version": "1.4.0", "sha256": "<hex sha-256 of the zip>"}
```

Build it with the package CLI from the **host** (any project that depends on `super_app_manager`), never by hand. You need `dart run`; `dart super_app_manager …` is not a command unless the package is globally activated.

```sh
dart run super_app_manager packmini [mini_app_dir] [out_dir]
dart run super_app_manager packmini path/to/mini_app --bundle-version 1.4.0 -- --no-tree-shake-icons
dart run super_app_manager packmini path/to/mini_app --serve 8099
# in this repo only:
melos run pack:mini
# or: tool/pack_mini_app.sh [mini_app_dir] [out_dir]   # wraps the same CLI
```

The command runs `flutter build web --release --no-web-resources-cdn --base-href / --no-source-maps`, zips `build/web` with `index.html` at the root, and prints the SHA-256, the `offline` JSON and the `--dart-define`s for the dev host. `--no-web-resources-cdn` bundles CanvasKit, so the app starts with no network. Extra Flutter flags go after `--`. Env aliases: `VERSION`, `BUILD_ARGS`, `SERVE`. `camera_mini_app` needs `--no-tree-shake-icons` because the iconsax font can't be subset. Flags: `packages/super_app_manager/README.md`.

How the host serves it:

- iOS: `miniapp://<key>/` through a `WKURLSchemeHandler`. The host also injects a `fetch` wrapper because WebKit gives custom-scheme responses no status or headers.
- Android: `https://<key>.miniapp.internal/`, intercepted in the WebView. Custom schemes get an opaque origin on Android, which breaks `fetch` and storage.
- Each mini app gets its own origin, so WebView storage is never shared between mini apps.
- Paths without a file fall back to `index.html`. Links inside the bundle stay in the mini app.
- Install rules: https only (http allowed in debug), SHA-256 must match, zip entries escaping the bundle directory are rejected, and a bundle only becomes visible once it is fully extracted. The previous version is kept; older ones are deleted.
- `SuperAppOffline.preload(catalog)` installs bundles ahead of the first launch.

Bundle rules for mini app authors:

- Must start with **no network**. Roboto is bundled, but Flutter downloads fallback fonts for Arabic, CJK and emoji from Google's CDN. Ship fonts covering every language you display as assets.
- API calls still need the network: send them through the outbox (section 6) or handle offline yourself, watching `shell.isOnline`.
- Bump `version` for every release. The host only installs a bundle whose `version` differs from the installed one.

### WebAssembly builds

Flutter web mini apps can be built with `--wasm`, for live hosting (`flutter build web --wasm`), bundles (`dart run super_app_manager packmini path/to/mini_app -- --no-tree-shake-icons --wasm`) or the dev server (`flutter run -d web-server --wasm`). `camera_mini_app` compiles cleanly, and the bridge (`dart:js_interop`, `package:web`) works under dart2wasm. `kIsWasm` tells you at runtime which build is running; `camera_mini_app` logs it and shows it on its settings screen.

A `--wasm` release build contains both a WebAssembly build (`dart2wasm` / `skwasm`) and a JavaScript fallback (`dart2js` / `canvaskit`). Flutter's loader (`flutter.js`) picks one per WebView:

| WebView | Default result | Why |
|---|---|---|
| iOS WKWebView | **JavaScript** | Flutter's default `wasmAllowList` is `{blink: true, gecko: false, webkit: false}` |
| iOS with `wasmAllowList: {webkit: true}` | **WebAssembly** (tested on iOS 26.5, live URL and `miniapp://` bundle) | Opt-in; WebKit supports WasmGC |
| Android System WebView, Chrome 119 or newer | **WebAssembly** (expected; not tested here) | Blink is allowed and supports WasmGC |
| Android System WebView older than 119 (e.g. the emulator's 113) | **JavaScript** | "dart2wasm requires WasmGC support" |

To opt WebKit in, add `web/flutter_bootstrap.js` to the mini app:

```js
{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    wasmAllowList: { webkit: true },
    // verboseBuildSelection: true,   // logs why each build was skipped
  },
});
```

Rules:

- **Don't use `flutter run --wasm` with the default bootstrap.** Its debug build has no JavaScript fallback, so a WebView that rejects WebAssembly (any iOS, or an old Android WebView) shows "FlutterLoader could not find a build compatible" and stays on the verifying screen. With the custom bootstrap above, the dev server also lists a JavaScript build.
- The bundle server already sends `application/wasm`, and the iOS `fetch` wrapper restores the headers `WebAssembly.compileStreaming` needs, so bundles need no host changes.
- The host sends no COOP/COEP headers, so the page isn't cross-origin isolated, and Flutter's loader then runs `skwasm` single-threaded. It works, just without the multi-threaded renderer.
- A WebAssembly bundle is a little larger (`camera_mini_app`: 16.2 MB versus 15.3 MB for JavaScript only), because it ships both builds.

### 2C. Dev URL (integration)

```sh
melos run dev:host
# or: tool/dev_mini_app.sh [mini_app_dir] [port]   (defaults: apps/camera_mini_app 55414)
HOST_DEVICE=<device id> melos run dev:host
```

This serves the mini app with `flutter run -d web-server` (log `/tmp/miniapp-dev.log`, pid `/tmp/miniapp-dev.pid`) and runs the host with `--dart-define=DEV_MINI_APP_URL=http://localhost:<port>`. The host lists a **"Dev mini app"** (`id: dev-mini-app`) first, with every permission plus `authScopes: ['profile','phone']`. On Android, the URL stays `localhost` and the script forwards the port with `adb reverse` (the VS Code config does it in a pre-launch task). `10.0.2.2` or a LAN IP over http isn't a secure context, and `10.0.2.2` is too slow for debug builds. Android WebView has no `navigator.permissions`, so debug hosts inject a stand-in (debug mini apps otherwise crash before `main` in `geolocator_web`).

- Hot reload the mini app: `kill -USR1 $(cat /tmp/miniapp-dev.pid)`. Hot restart: `-USR2`.
- To test an offline bundle in the dev host, add the three defines `dart run super_app_manager packmini` prints: `DEV_MINI_APP_BUNDLE_URL`, `DEV_MINI_APP_BUNDLE_VERSION` and `DEV_MINI_APP_BUNDLE_SHA256`. Once a bundle is installed, the host prefers it over the dev URL, so repack or change the defines to see new code.
- Debug builds log every bridge call and the mini app's console as `[miniapp:<name>]`. The WebView is inspectable from Safari (iOS) and `chrome://inspect` (Android).

### 2D. Standalone native

```sh
cp apps/camera_mini_app/dev_config.example.json apps/camera_mini_app/dev_config.json   # once; gitignored
cd apps/camera_mini_app && flutter run --dart-define-from-file=dev_config.json
```

`MobileShellService` runs the same `CapabilityRegistry` handlers in-process, so the camera, scanner, location, share and so on are real. Config keys: `DEV_USER_ID`, `DEV_THEME`, `DEV_LOCALE`, `DEV_API_ENDPOINT`, `DEV_EXCHANGE_TOKEN` (deprecated). In debug, a floating panel toggles theme and EN/AR to simulate config pushes. The mini app needs native permission strings (`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSLocationWhenInUseUsageDescription`) and `ShellContext.navigatorKey` set, so handlers can show UI.

SSO, deep links, the origin policy and offline bundles only exist inside the host. Test them with mode C or B.

---

## 3. The catalog entry (`MiniAppEntity`)

`packages/super_app_manager/lib/src/mini_app_entity/mini_app_entity.dart`. JSON keys:

```json
{
  "id": "events",                         // unique; used in deep links, storage, consent
  "name": "Events",
  "logo_url": "https://…/logo.png",
  "description": "…",
  "version": "1.4.0",                     // shown in "About app"
  "required_version": "1.0.0",            // mini app `version` must be >= this; otherwise UnauthorizedReason.version
  "url": "https://events.example.com",    // live URL; defines the allowed bridge origin
  "primary_color": "#007A3D",
  "required_permissions": ["camera", "scan", "location", "fileSave", "share", "uri", "drafts", "outbox", "auth", "alarm", "microphone", "forms", "payment"],
  "auth_scopes": ["profile", "phone"],    // SSO scopes this mini app may request (default [])
  "offline": {"url": "https://cdn…/events-1.4.0.zip", "version": "1.4.0", "sha256": "…"},  // optional
  "api_key": null                         // deprecated: leave unset
}
```

- `required_permissions` is the allow-list. Any capability whose permission isn't listed returns `permissionDenied`. Device capabilities (`camera`, `scan`, `location`, `fileSave`, `share`, `uri`, `alarm`, `microphone`) also prompt the user the first time; the choice is stored in `SuperAppPermissions.consent`. `auth` has its own consent sheet. `microphone` (and `camera` for video) also gates WebView `getUserMedia` for WebRTC.
- If `api_key` is set (legacy), the mini app isn't shown until it calls `verify()` with that key. New entries leave it unset.
- `required_version` is enforced: if the catalog `version` is lower, the host shows `UnauthorizedReason.version` and does not load the WebView.
- The demo catalog is hard-coded in `apps/super_app_mobile/lib/features/home/domain/repositories/i_home_repository.dart`. A real host fetches it from a server.

---

## 4. Lifecycle inside the host

1. **Loading.** The WebView starts loading `url` or the bundle. Before any page script runs, the host defines:
   - `window.superAppHost = Object.freeze({ protocol: 1, host: "<host app id>", launchRoute: "<route>" | null })`
   - `window.flutter_inappwebview` (the bridge), followed by the `flutterInAppWebViewPlatformReady` event
   - `window.superAppSetScrollOffset(px)`, a console stringifier and scroll tracking
2. **Verifying.** The page finished loading. The host shows a "verifying" overlay until the mini app's **first bridge call**.
3. **Verified.** The overlay goes away on the first `getConfiguration`, `shellInvoke` or `verifyApiKey` call from the allowed origin in the main frame. `getShellService()` calls `getConfiguration` automatically on start. A non-Flutter mini app **must call the bridge on start**, or it stays behind the overlay.
4. **Error** (the page failed to load; retry screen) or **Unauthorized** (`required_version` too low, or a legacy API key mismatch).

While the mini app is open, the host pushes changes to it:

| Host → mini app | JS function the mini app defines | Argument | Dart side |
|---|---|---|---|
| Config changed (theme, locale, user, online status) | `window.onConfigChanged(json)` | `AppConfig` JSON string | `shell.config` (`ValueListenable<AppConfig?>`) |
| Deep link while open | `window.onNavigate(route)` → return `true` if handled | route string | `NavigateEvent` in `shell.events` |
| Outbox item sent or failed | `window.onOutboxChanged(json)` | `OutboxItem` JSON string | `shell.outboxChanges` |
| Signed-in user changed | `window.onSessionChanged(userIdOrNull)` | string or `null` | `shell.sessionChanges` |
| Closed (kept alive) / reopened warm | `window.onVisibilityChanged(visible)` | boolean | `shell.visibilityChanges` |

Pushes that arrive before a function is defined are dropped (`typeof fn === 'function' && fn(...)`), so read the current state yourself once ready (`getConfiguration`).

**Keep-alive.** When the user closes a mini app, the host keeps its WebView alive for a while (`SuperAppKeepAlive.duration`, 3 minutes by default) instead of destroying it. Reopening it within that time reattaches the same page instantly: no reload, no Flutter engine restart and no verifying overlay. What the mini app sees:

- On close: `onVisibilityChanged(false)`. Pause timers, animations, polling and camera or location use. On Android the WebView's timers are also paused.
- On a warm reopen: `onConfigChanged` (the current config), then `onVisibilityChanged(true)`, and `onNavigate(route)` only if it was opened through a deep link. Opened from the catalog, it stays where the user left it: in-memory state (forms, scroll position, navigation stack) is still there.
- While parked, every capability that shows UI (pickers, scanner, consent, save file) fails, because there's no screen to show it on. Background calls such as drafts and the outbox still work.
- A parked WebView is destroyed when the time runs out, when more than `SuperAppKeepAlive.maxEntries` (3) are parked (the oldest goes first), on memory pressure, when the signed-in user changes, when the catalog entry changes (e.g. a new version), or when its web content process crashes. The next open is then a normal cold start, so don't depend on keep-alive for correctness.

`AppConfig`: `userId`, `theme` (`"dark"` / `"light"`), `apiEndpoint`, `deviceLocale` (e.g. `"en_US"`), `topSafeArea`, `isOnline`, and the deprecated `exchangeToken`.

---

## 5. Which source the host loads

| Installed bundle | Online | Loads from |
|---|---|---|
| any | yes | `url`; a missing or older bundle is installed in the background for next time |
| any | no | disk (the newest installed version) |
| none | no | nothing (error screen) |

A host can also start online opens from the installed bundle, with no download to wait for, by setting `SuperAppOffline.openInstalled` (null by default):

```dart
SuperAppOffline.openInstalled = (miniApp, kept) =>
    kept.version == miniApp.offline!.version || stillFits(kept.version);
```

| Installed bundle | Online, with the hook | Loads from |
|---|---|---|
| any the hook answers `true` for | yes | disk; a newer declared version is installed behind it, for next time |
| one the hook answers `false` for, or none | yes | `url`, installing the declared version in the background |
| any, but the catalog declares no `offline` | yes | `url` |

People then run the previous build once after each release, so the hook must turn down copies that no longer fit the mini app's servers. A copy that does not call the bridge within `KeptCopyWatch.timeout` (15 s on screen, from when the WebView began loading it) or whose document fails is replaced by the `url`. It is passed over online for a day when its document failed, or when it was silent twice with no start in between: once can be a busy phone. A reload decides again.

The allowed bridge origins are the `url` origin and the local bundle origin.

---

## 6. Mini app API (Flutter, `super_app_bridge`)

Setup, in `main()`:

```dart
final navigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ShellContext.navigatorKey = navigatorKey;   // standalone: lets handlers show UI
  final shell = getShellService();            // also sets ShellService.instance
  runApp(MyApp(shell: shell));
}

// MaterialApp:
//   navigatorKey: navigatorKey,
//   initialRoute: shell.launchRoute,              // deep-link route, or null
//   navigatorObservers: [scrollReporter],         // ShellScrollReporter(shell)
//   builder: (c, child) => scrollReporter.wrap(child!),
```

- Don't pass `apiKey` and don't call `verify()`. Both are deprecated, and only needed while a catalog still sets `api_key`.
- `ShellScrollReporter` tells the host's app bar when content scrolls under it. A Flutter canvas never scrolls the DOM, so the host can't see it otherwise.
- Anywhere in the app: `ShellService.instance`. In tests: `ShellService.instance = FakeShell();`.

State: `shell.isInSuperApp`, `shell.runtime`, `shell.config`, `shell.isOnline`, `shell.launchRoute`, `shell.hostId`, `shell.events`, `shell.isReady`, `shell.visibilityChanges`.

Every call returns its result or throws `ShellException(code, message)`:

| Shortcut | Wire `op` | Permission | Returns |
|---|---|---|---|
| `pickImage({source})` | `pickImage` | `camera` | base64 `String` |
| `scanQr()` | `scanQr` | `scan` | `String` |
| `pickLocation()` | `pickLocation` | `location` | `GeoPoint` |
| `saveFile(name, bytes)` | `saveFile` | `fileSave` | `void` |
| `share(text, {subject, …})` | `share` | `share` | `void` |
| `openUri(uri)` | `launchUri` | `uri` | `bool`. Web, phone, mail, SMS and map links open; other apps ask the user; `javascript:`, `data:`, `file:`, `content:`, `intent:` are refused |
| `drafts(service).save/get/list/delete/clear`, `listAllDrafts()`, `clearAllDrafts()` | `saveDraft`, `getDraft`, `listDrafts`, `deleteDraft`, `clearDrafts` | `drafts` | `DraftInfo` / `Draft?` / `List` / `bool` / `int` |
| `enqueueRequest`, `listOutbox`, `removeOutboxItem`, `flushOutbox` | same names | `outbox` | `OutboxItem` / `List` / `bool` / `int` |
| `authorize({scopes, codeChallenge, nonce})` | `authorize` | `auth` | `AuthCode` |
| `getAccessToken({scopes})` | `getAccessToken` | `auth` | `AccessToken` |
| `scheduleAlarm`, `cancelAlarm`, `listAlarms` | same names | `alarm` | `ScheduledAlarm` / `bool` / `List` |
| `setCallActive(bool)` | `setCallActive` | `microphone` | `void` |
| `reportIncomingCall({callId, callerName, …})` | `reportIncomingCall` | `microphone` | `void` |
| `reportOutgoingCall({callId, callerName, …})` | `reportOutgoingCall` | `microphone` | `void` |
| `endCall(id)` | `endCall` | `microphone` | `void` |
| `updateCall(id, {muted, held, connected})` | `updateCall` | `microphone` | `void` |
| `takePendingCall()` | `takePendingCall` | `microphone` | `CallInfo?` |
| `printForm(form, {data, action, fileName, language})` | `printForm` | `forms` | `PrintFormResult` |
| `requestPayment(paymentId)` (package `super_app_payments`) | `requestPayment` | `payment` | `PaymentResult` |

Error codes (`ShellErrorCode`):

| Code | Meaning |
|---|---|
| `cancelled` | The user dismissed a picker, prompt or consent sheet. Usually ignore it. |
| `permissionDenied` | Permission missing from `required_permissions`, the user denied it, or a scope not in `auth_scopes`. |
| `notSupported` | Not inside a Super App, the host is too old, or there's no implementation (e.g. no SSO provider). |
| `unknownCapability` | The host has no handler for `op`. |
| `unauthenticated` | Nobody is signed in to the Super App (SSO). |
| `failed` | Anything else, including bridge failures and limit violations. |

```dart
try {
  final code = await shell.scanQr();
} on ShellException catch (e) {
  if (e.isCancelled) return;
  showError(e.code, e.message);
}
```

### Features in brief

- **Drafts** (unfinished forms): stored by the host per user, mini app, service and id. Autosave with a ~600 ms debounce and delete after submit. Use `ttl:` for expiry and `schemaVersion:` for migrations. Limits: 512 KB per draft, 200 drafts per user per mini app. Don't keep files in drafts; save them with `saveFile` and store the name.
- **Outbox** (requests that must eventually reach the server): sent now if possible, otherwise retried with backoff from 5 s up to 1 h, honoring `Retry-After`, up to 8 attempts, even after the mini app closes. Same-`service` requests are sent in order. An `Idempotency-Key` header (the item id) is added unless you set one. A 2xx response means `sent`; 408, 429 and 5xx are retried; any other 4xx is `failed`. By default a mini app may only queue requests to its own host and its subdomains. Headers are stored as given, so a queued token can expire; queue again with a fresh token if it fails with 401.
- **SSO**: the user signs in to the Super App once, and mini apps never show a login screen. `authorize(scopes:, codeChallenge:, nonce:)` returns a one-time code for **your backend** to redeem server to server (preferred). Your backend starts each login: it keeps a PKCE verifier and a nonce and gives the frontend only the S256 challenge and the nonce; it redeems the code with the verifier and checks the ID token's nonce. Missing or malformed values fail with `invalidRequest`. On any failure, start a new login; never reuse a code. `getAccessToken(scopes:)` returns a short-lived token for your API (when there's no backend); the host caches it. The first request per user, mini app and scope set shows a consent sheet; afterwards it's silent. `sessionChanges` emits the new user id, or `null` on sign-out; drop local session data then. Outside the Super App, use your own login redirect.
- **Payments** (`packages/super_app_payments`, only on hosts that install it; others answer `unknownCapability`): your backend creates the order and its amount; `shell.requestPayment(paymentId)` shows the shell's sheet and the gateway page. The result is for the screen only: deliver when your backend gets the signed `payment.paid` event. After `pending`, ask your backend; never create a second order.
- **Deep links**: `superapp://m/<miniAppId>/<route>?query#fragment` (the scheme is per host, `SuperAppHost.deepLinkScheme`). On a cold open the route arrives as `shell.launchRoute`; while the mini app is open it arrives as `NavigateEvent`. Routes are validated: a single leading `/`, no scheme or host, no backslashes or control characters, at most 2048 characters. Treat them as user input.
- **Home Screen shortcuts**: host-owned (`SuperAppShortcuts.pin`), not a mini-app capability. URI is `superapp://s/<miniAppId>` — host `s` is never a launch route. Native pin lives in the `super_app_manager` plugin. Android pins a launcher shortcut; iOS adds a Home Screen quick action (long-press the Super App icon); macOS is unsupported. A cold tap skips Super App Home and opens that mini app full screen (`LoadingMiniAppScreen` splash). Close returns to Super App Home.
- **Online status**: `shell.isOnline`, updated through config pushes.
- **Printable forms**: `shell.printForm('leave-request', data: {...})` fills one of **this mini app's** templates (designed by a manager in the host's admin app) and the host previews, prints, shares or returns the PDF (`action:`). It renders on the device, so it works offline once the host synced. Templates use `{{field}}` for your data, `{{@variable}}` for manager values like `{{@logo}}`, and `{{check}}` / `{{#if}}` / `{{#each}}`. Send display-ready strings (formatted dates, names). `result.missing` lists placeholders you did not fill. An unknown form fails with `failed`; a host without forms answers `unknownCapability`, so hide the print button then. Syntax: `packages/super_app_forms/README.md`.
- **WebRTC / VoIP**: declare `microphone` (and `camera` for video). `getUserMedia` is granted only for the mini app's main-frame origin after consent and the OS prompt. Call `shell.setCallActive(true)` for the duration of the call so keep-alive does not expire or pause the WebView. Incoming lock-screen ringing is host-native (CallKit + PushKit on iOS, ConnectionService + full-screen intent on Android). A push payload must include `miniAppId` and `callId`; answer opens this mini app. While open, `shell.reportIncomingCall(...)` rings the same OS UI. Read `shell.takePendingCall()` / `shell.callActions` for the join payload, then WebRTC. `setCallActive(false)` and `endCall` end the system call. The PushKit token is host-owned (`SuperAppCalls.voipToken`); do not expect it inside the mini app.

---

## 7. Raw JavaScript protocol (any web stack)

Use this for React, Vue, plain HTML and so on. It's the same protocol `WebShellService` uses. Every value crosses the bridge as a **JSON string**.

```js
const inSuperApp = () => 'superAppHost' in window || 'flutter_inappwebview' in window;

const bridgeReady = new Promise((resolve) => {
  if (window.flutter_inappwebview?.callHandler) return resolve();
  window.addEventListener('flutterInAppWebViewPlatformReady', () => resolve(), { once: true });
});

async function invoke(op, payload = null) {
  await bridgeReady;
  const raw = await window.flutter_inappwebview.callHandler(
    'shellInvoke', JSON.stringify({ op, payload }));
  if (raw == null) throw Object.assign(new Error('Host too old'), { code: 'notSupported' });
  const res = typeof raw === 'string' ? JSON.parse(raw) : raw;
  if (!res.ok) throw Object.assign(new Error(res.message || res.code), { code: res.code });
  return res.data;
}

async function getConfig() {
  await bridgeReady;
  const raw = await window.flutter_inappwebview.callHandler('getConfiguration');
  return raw ? JSON.parse(raw) : null;
}

// On start: this first call also dismisses the host's "verifying" overlay.
if (inSuperApp()) getConfig().then(applyConfig);

window.onConfigChanged   = (json) => applyConfig(JSON.parse(json));
window.onNavigate        = (route) => { router.push(route); return true; };
window.onOutboxChanged   = (json) => updateOutbox(JSON.parse(json));
window.onSessionChanged  = (userId) => { if (userId == null) signOutLocally(); };
window.onVisibilityChanged = (visible) => { visible ? resumeWork() : pauseWork(); };
window.onCallAction = (json) => onCall(JSON.parse(json)); // {action, callId, miniAppId, payload, …}

const launchRoute = window.superAppHost?.launchRoute ?? null;
const hostId      = window.superAppHost?.host ?? null;
```

Payloads and results (`data`) per `op`. Times are epoch milliseconds and bytes are base64:

| `op` | `payload` | `data` |
|---|---|---|
| `pickImage` | `{source: "gallery" \| "camera"}` | base64 string |
| `scanQr` | `null` | string |
| `pickLocation` | `null` | `{lat, lng}` |
| `saveFile` | `{fileName, bytes}` | `null` |
| `share` | `{text, subject?, mimeType?, fileName?, bytes?}` | `null` |
| `launchUri` | `"https://…"` (string) | boolean |
| `saveDraft` | `{service, id, data, title?, schemaVersion?, ttlSeconds?}` | `{service, id, title, schemaVersion, updatedAt, expiresAt}` |
| `getDraft` | `{service, id}` | the same plus `data`, or `null` |
| `listDrafts` / `clearDrafts` | `{service}` (`null` = all) | list of draft infos / number |
| `deleteDraft` | `{service, id}` | boolean |
| `enqueueRequest` | `{url, method, headers, body, service, id?, maxAttempts?}` | `{id, service, method, url, status: "pending"\|"sent"\|"failed", attempts, createdAt, updatedAt, nextAttemptAt, lastError, responseStatus, responseBody}` |
| `listOutbox` / `flushOutbox` | `{service}` | list of items / pending count |
| `removeOutboxItem` | `{id}` | boolean |
| `authorize` | `{scopes: [...], codeChallenge, codeChallengeMethod: 'S256', nonce}` | `{code, expiresAt, scopes}` |
| `getAccessToken` | `{scopes: [...]}` | `{token, tokenType, expiresAt, scopes}` |
| `requestPayment` | `{paymentId}` | `{paymentId, status: "paid"\|"pending"\|"failed"}` |
| `setCallActive` | `true` \| `false` | `null` |
| `reportIncomingCall` / `reportOutgoingCall` | `{callId, callerName, handle?, hasVideo?, route?, payload?}` | `null` |
| `endCall` | `{callId}` | `null` |
| `updateCall` | `{callId, muted?, held?, connected?}` | `null` |
| `takePendingCall` | `null` | `{callId, miniAppId, callerName, handle, hasVideo, route, payload, outgoing}` or `null` |

The source of truth for these shapes is the `toJson` / `fromJson` methods in `packages/super_app_common/lib/capabilities/`.

App bar scroll state: DOM scrolling is detected automatically. A canvas-based UI should call `window.superAppSetScrollOffset(px)` when it scrolls.

Legacy per-operation handlers (`openCamera`, `openScanner`, `openLocationPicker`, `onLaunchUriCall`, `onFileSave`, `onShare`) still work through `LegacyBridgeAdapter`. Don't use them in new code.

---

## 8. Host-side integration checklist

To add a mini app to a host:

1. Add a catalog entry (section 3) with the minimum `required_permissions`, and `auth_scopes` if it signs in.
2. Optionally publish an offline bundle and add `offline`. Call `SuperAppOffline.preload(catalog)` after fetching the catalog.
3. Open it:

```dart
Navigator.push(context, MaterialPageRoute(builder: (_) => MiniAppHostScreen(
  miniApp: entity,
  hostScreenType: HostScreenType.embedded,   // host app bar; or HostScreenType.fullScreen
  config: appConfig,                         // userId, theme, locale, apiEndpoint, isOnline…
  initialRoute: route,                       // optional, from a deep link
)));
```

One-time **Android Gradle** setup: apply `packages/super_app_manager/android/host_desugaring.gradle` from the host's **project** `android/build.gradle.kts` (not `app/build.gradle.kts`), at the top, before other `subprojects` blocks. Alarms pull in `flutter_local_notifications`, which requires core library desugaring on `:app`. The plugin cannot set that after `:app` is evaluated. See root `ReadMe.md` Step 5.

```kotlin
findProject(":super_app_manager")?.let { manager ->
    apply(from = File(manager.projectDir, "host_desugaring.gradle"))
}
```

One-time host setup in `main()` (see `apps/super_app_mobile/lib/main.dart`):

```dart
SuperAppHost.id = (await PackageInfo.fromPlatform()).packageName;
SuperAppHost.deepLinkScheme = 'superapp';    // must be unique per super app on the device
SuperAppAuth.provider = MyIdpAuthProvider(); // SSO; the demo uses DemoAuthProvider (fake)
SuperAppOutbox.start();
await SuperAppAlarms.start();
await SuperAppShortcuts.start();
await SuperAppCalls.start(localizedName: 'Super App');
// SuperAppCalls.actions → open the mini app on CallAction.answered
// SuperAppCalls.voipTokenChanges → upload the PushKit token to the call gateway
```

On sign-out or account switch: `await SuperAppHost.signOut(user.id)`, then update `AppConfig.userId`. Do not call the individual revoke/clear APIs.

Optional host customization:

- `SuperAppManagerUiScope(ui: SuperAppManagerUi(...))`: replace the app bar, loading, verifying, error, unauthorized, external-link, save-file, scanner, location, info, consent and report UI.
- `SuperAppManagerLocalizations(locales: {...})`: strings (English and Arabic built in).
- `CapabilityRegistry.instance.register(...)`: host-specific capabilities.
- `SuperAppKeepAlive.duration` / `maxEntries`: how long and how many closed mini apps stay warm (`Duration.zero` turns it off). `SuperAppKeepAlive.clear()` destroys all parked WebViews (or one, with `miniAppId:`). Host logout already clears them.
- Revoke one mini app from Settings with `SuperAppAuth.consent.revoke(userId, miniAppId:)` / `SuperAppPermissions.consent.revoke(...)`.
- `SuperAppAlarms.taps` opens the mini app; `url` destinations are launched by the host.

To add a new capability (affects every mini app): define it in `Capabilities` (common), add a `CapabilityHandler` in the manager's `defaultCapabilityHandlers()`, optionally add a shortcut in `ShellOperations` (bridge), and add a codec round-trip test in `capability_registry_test.dart`.

For a capability specific to one super app or mini app (no package changes): share an identical `ShellCapability` between host and mini app (prefixed name like `acme.loyaltyPoints`, own permission), implement a `CapabilityHandler` in the host app and call `CapabilityRegistry.instance.register(...)` before `runApp`, and add the permission to the allowed mini apps' `requiredPermissions`. The mini app calls `getShellService().invoke(...)` and handles `unknownCapability` (super apps without it). Standalone native runs use the mini app's own registry, so register a (fake) handler there too. Full walkthrough: README, "App-specific capabilities".

---

## 9. Rules and pitfalls

- **Never** add native plugins (`image_picker`, `geolocator`, …) to a mini app's web code path. Go through `shell.*`.
- **Always** make a bridge call on start (Flutter's `getShellService()` does it for you). Otherwise the mini app stays behind the verifying overlay.
- Keep one origin. No cross-origin redirects, and no bridge calls from iframes.
- Declare exactly the permissions you use. Missing ones return `permissionDenied` at runtime, not at build time.
- Handle `cancelled` silently and `notSupported` gracefully, since the same code also runs in a plain browser.
- Don't store user data in WebView `localStorage` for anything that matters. Use drafts. WebView storage can be evicted on iOS and differs between modes.
- Don't put secrets in a mini app. Its JavaScript is public; that's why the API key was deprecated.
- Don't use `AppConfig.exchangeToken` in new code. Use `authorize` / `getAccessToken`.
- Offline bundles must start without the network: bundle CanvasKit (`dart run super_app_manager packmini` does this) and ship fonts for non-Latin scripts.
- Bump the bundle `version` on every release. The SHA-256 must match the uploaded zip exactly; repack instead of editing the zip.
- Deep-link routes are untrusted input. Validate query parameters before acting on them.
- A mini app may be closed and reopened without reloading (keep-alive). Do the start-up work once, pause background work on `onVisibilityChanged(false)`, and handle `onNavigate` for reopens. Don't assume a reopen starts at `launchRoute`.
- On Android emulators with an old System WebView (e.g. Chrome 113), a debug (DDC) Flutter web build may not start. Release builds and bundles work.

---

## 10. File map

| Concern | Path |
|---|---|
| Capability catalog and wire names | `packages/super_app_common/lib/capabilities/capabilities.dart`, `lib/events_handler.dart` |
| Envelopes and error codes | `packages/super_app_common/lib/capabilities/shell_capability.dart` |
| `AppConfig` | `packages/super_app_common/lib/models/app_config.dart` |
| Mini app web shell | `packages/super_app_bridge/lib/src/shell_service_web.dart` |
| Typed shortcuts | `packages/super_app_bridge/lib/src/shell_operations.dart` |
| Catalog entry | `packages/super_app_manager/lib/src/mini_app_entity/mini_app_entity.dart` |
| Host screen, bridge setup | `packages/super_app_manager/lib/src/presentation/mini_app_host_screen.dart`, `lib/src/domain/repositories/mini_app_bridge_repository_impl.dart` |
| Injected scripts (`superAppHost`, scroll) | `packages/super_app_manager/lib/src/utils/web_user_events.dart` |
| Origin policy | `packages/super_app_manager/lib/src/utils/bridge_origin_policy.dart` |
| Offline bundles | `packages/super_app_manager/lib/src/offline/` |
| Printable forms | `packages/super_app_forms/` (templates, engine, PDF, editor), `packages/super_app_manager/lib/src/forms/`, `lib/src/capabilities/handlers/print_form_handler.dart` |
| Payments | `packages/super_app_payments/`, `tool/test_backends/payments_server/`; try with `PAYMENTS=1 tool/dev_mini_app.sh` |
| Drafts / outbox / SSO / alarms | `packages/super_app_manager/lib/src/{drafts,outbox,auth,alarms}/`, `lib/src/capabilities/handlers/` |
| Android core library desugaring | `packages/super_app_manager/android/host_desugaring.gradle` (apply from host `android/build.gradle.kts`) |
| Home Screen shortcuts | `packages/super_app_manager/lib/src/shortcuts/`, `apps/super_app_mobile/lib/features/deep_links/shortcut_launch_gate.dart` |
| Keep-alive | `packages/super_app_manager/lib/src/keep_alive/super_app_keep_alive.dart` |
| Deep links | `packages/super_app_manager/lib/src/deep_links/mini_app_deep_link.dart`, `apps/super_app_mobile/lib/features/deep_links/deep_link_handler.dart` |
| Example mini app | `apps/camera_mini_app/lib/main.dart` |
| Demo catalog | `apps/super_app_mobile/lib/features/home/domain/repositories/i_home_repository.dart` |
| Pack CLI | `packages/super_app_manager/bin/super_app_manager.dart` (`dart run super_app_manager packmini`) |
| Scripts | `tool/pack_mini_app.sh` (wraps the CLI), `tool/dev_mini_app.sh` |
