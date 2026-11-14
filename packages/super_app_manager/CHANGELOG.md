## Unreleased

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
