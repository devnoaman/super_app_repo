## Unreleased

* `HostButton`: a screen reader says its label once, not twice.
* The location picker uses OpenStreetMap (`flutter_map`) instead of Google
  Maps. Remove the Maps key and `GMSServices` from your host. `SuperAppMap`
  sets the tile server, user agent and credit.
* Security: release builds refuse mini apps whose `url` isn't https; host
  pushes only reach the mini app's own origin; `launchUri` refuses code, file
  and intent links and asks before opening other apps; an https page's link to
  http counts as external; mini apps no longer see the text of host errors.
* `isSecureUrl` for hosts that check their own URLs.
* `payment` permission name and icon, and exports of `HostButton`, `HostTone`,
  `MiniAppMark` and `ShellColor`, for the new `super_app_payments` package.
* `SuperAppOffline.openInstalled`: a host can let online opens start from the
  offline bundle already on the phone, while a newer one installs behind it.
  Off by default. A copy that does not start is replaced by the mini app's
  `url`; one that is broken, or silent twice in a row, is passed over online
  for a day.
* An offline page no longer sends its requests for Google's fonts to a file
  the host does not have.
* A page that loads but never calls the shell bridge (a mini app built
  without `super_app_bridge`) is shown after
  `MiniAppHostController.handshakeTimeout` (8 s) instead of staying on the
  "Preparing environment" cover. A warning names the app. Apps that still
  send an API key keep waiting for `verifyApiKey`.
* A Flutter web mini app stays under the loading screen until it has painted
  its first frame, not only until it calls the bridge: it used to be shown
  empty in between. After `MiniAppHostController.firstFrameTimeout` (10 s) it
  is shown anyway. Nothing to change in mini apps; other web pages are shown
  as before.
* Notification sounds: `SuperAppSounds` keeps the host's switch (mutes the host
  and every mini app) and one per mini app (mutes that app only). Mini apps
  read and set their own with `notificationSound()` / `setNotificationSound()`
  (no permission needed). Alarms and the new `SuperAppAlarms.notify` banner
  follow both; muted notifications still arrive, silently.
* Host messages: `SuperAppMessages.send(miniAppId, topic, data)` passes
  something the host learned (such as a realtime push from its server) to that
  mini app while it is open. Mini apps receive it as
  `shell.hostMessages(topic)` (`HostMessageEvent`, JS handler `onHostMessage`).
* Printable forms: `printForm` capability (`forms` permission). `SuperAppForms`
  keeps the host's templates and variables for offline use (`fetcher`, `sync`);
  `PrintFormHandler` fills a template, renders the PDF on the device and
  previews, prints, shares or returns it. `SuperAppManagerUi.formPreview`
  replaces the built-in preview. Templates and the editor widget live in the
  new `super_app_forms` package.
* CLI: `dart run super_app_manager packmini` builds an offline zip from any
  project that depends on this package (replaces copying `tool/pack_mini_app.sh`).
* Incoming lock-screen ringing: CallKit + PushKit (iOS) and ConnectionService +
  full-screen incoming UI (Android). Mini apps call `reportIncomingCall` /
  `takePendingCall` / `callActions`; the host starts `SuperAppCalls` and
  forwards FCM with `IncomingCallNotifier.show` or `handlePush`.
* WebRTC in mini-app WebViews: `microphone` catalog permission, `getUserMedia`
  gated on allow-list + consent + OS, `shell.setCallActive` so keep-alive does
  not expire or pause a live call.
* `SuperAppHost.signOut(userId)` — one host call on logout or account switch:
  parked WebViews, cached tokens, auth and permission consent, drafts, outbox,
  and scheduled alarms (OS notifications are cancelled).
* Catalog `required_version` is enforced (`UnauthorizedReason.version`).
* First-use user consent for device capabilities (`SuperAppPermissions`).
* Default "Send report" shares diagnostic text; override `sendReport` to post
  to a backend.
* Catalog `storage` permission removed (it was never a capability).
