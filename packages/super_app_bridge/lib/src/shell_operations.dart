import 'dart:typed_data';

import 'package:super_app_common/super_app_common.dart';

import 'shell_service_interface.dart';

/// Typed shortcuts for the built-in [Capabilities]. Each throws
/// [ShellException] (`e.isCancelled` when the user dismissed the UI).
extension ShellOperations on ShellService {
  /// Whether the host device has a network connection. Listen to [config]
  /// to react to changes.
  bool get isOnline => config.value?.isOnline ?? true;

  /// Returns the picked image as base64.
  Future<String> pickImage({
    ImagePickSource source = ImagePickSource.gallery,
  }) => invoke(Capabilities.pickImage, PickImageRequest(source: source));

  Future<String> scanQr() => invoke(Capabilities.scanQr, null);

  Future<GeoPoint> pickLocation() => invoke(Capabilities.pickLocation, null);

  Future<void> saveFile(String fileName, Uint8List bytes) => invoke(
    Capabilities.saveFile,
    SaveFileRequest(fileName: fileName, bytes: bytes),
  );

  Future<void> share(
    String text, {
    String? subject,
    String? mimeType,
    String? fileName,
    Uint8List? bytes,
  }) => invoke(
    Capabilities.share,
    ShareRequest(
      text: text,
      subject: subject,
      mimeType: mimeType,
      fileName: fileName,
      bytes: bytes,
    ),
  );

  /// Returns whether the URI was opened.
  Future<bool> openUri(Uri uri) => invoke(Capabilities.launchUri, uri);

  /// Fills this mini app's form template [form] with [data] and previews,
  /// prints, shares or returns it (`PrintFormAction`). The host renders it
  /// on the device, so it works offline once the host has synced its forms.
  /// Needs the `forms` permission.
  ///
  /// ```dart
  /// await shell.printForm('leave-request', data: {
  ///   'employee_name': leave.employeeName,
  ///   'leave_type': leave.typeCode,
  /// });
  /// ```
  Future<PrintFormResult> printForm(
    String form, {
    Map<String, Object?> data = const {},
    PrintFormAction action = PrintFormAction.preview,
    String? fileName,
    String? language,
  }) => invoke(
    Capabilities.printForm,
    PrintFormRequest(
      form: form,
      data: data,
      action: action,
      fileName: fileName,
      language: language,
    ),
  );

  /// Drafts of one feature of this mini app, e.g. `shell.drafts('booking')`.
  /// Stored by the host, per signed-in user. Needs the `drafts` permission.
  DraftStore drafts(String service) => DraftStore(this, service);

  /// Drafts of every feature, newest first.
  Future<List<DraftInfo>> listAllDrafts() =>
      invoke(Capabilities.listDrafts, null);

  /// Deletes every draft of this mini app. Returns how many were deleted.
  Future<int> clearAllDrafts() => invoke(Capabilities.clearDrafts, null);

  /// Hands a request to the host, which sends it now or when back online
  /// (retrying with backoff), even after this mini app is closed. Needs the
  /// `outbox` permission; the URL must be on a host the shell allows.
  Future<OutboxItem> enqueueRequest(OutboxRequest request) =>
      invoke(Capabilities.enqueueRequest, request);

  /// Oldest first, including sent and failed items until removed.
  Future<List<OutboxItem>> listOutbox({String? service}) =>
      invoke(Capabilities.listOutbox, service);

  /// Cancels a pending request or clears a finished one.
  Future<bool> removeOutboxItem(String id) =>
      invoke(Capabilities.removeOutboxItem, id);

  /// Retries pending requests now. Returns how many are still pending.
  Future<int> flushOutbox({String? service}) =>
      invoke(Capabilities.flushOutbox, service);

  /// Items as they are sent or fail while this mini app is open.
  Stream<OutboxItem> get outboxChanges => events
      .where((e) => e is OutboxChangedEvent)
      .map((e) => (e as OutboxChangedEvent).item);

  /// Signs in as the shell's user, without a login screen: returns a
  /// one-time code for your backend to exchange with the identity provider.
  /// The user is asked once per set of [scopes]. Needs the `auth`
  /// permission and [scopes] listed in the catalog's `auth_scopes`.
  ///
  /// Start every login on your backend: it creates a PKCE `code_verifier`
  /// and a [nonce], keeps both, and returns [codeChallenge]
  /// (`BASE64URL(SHA256(code_verifier))`) and [nonce]. Pass them here, then
  /// send the code back to that backend, which redeems it with the
  /// verifier and checks the ID token's nonce. Never create the verifier in
  /// the mini app's frontend.
  ///
  /// Throws `unauthenticated` when nobody is signed in to the shell,
  /// `cancelled` when the user declines, and `invalidRequest` when
  /// [codeChallenge] or [nonce] is malformed.
  Future<AuthCode> authorize({
    List<String> scopes = const [],
    required String codeChallenge,
    required String nonce,
  }) => invoke(
    Capabilities.authorize,
    AuthRequest(
      scopes: scopes,
      codeChallenge: codeChallenge,
      codeChallengeMethod: 'S256',
      nonce: nonce,
    ),
  );

  /// A short-lived token for your own API, for mini apps without a
  /// backend that could redeem [authorize]'s code. Call it before each
  /// request batch; the shell caches it until shortly before expiry.
  Future<AccessToken> getAccessToken({List<String> scopes = const []}) =>
      invoke(Capabilities.getAccessToken, AuthRequest(scopes: scopes));

  /// Asks the host to fire a notification or alarm at [at]. Tap opens
  /// [route] inside this mini app, or [url] (https meeting link). Needs
  /// the `alarm` permission.
  Future<ScheduledAlarm> scheduleAlarm({
    required DateTime at,
    required String title,
    String? body,
    AlarmStyle style = AlarmStyle.notification,
    String? id,
    String? route,
    String? url,
  }) => invoke(
    Capabilities.scheduleAlarm,
    ScheduleAlarmRequest(
      at: at,
      title: title,
      body: body,
      style: style,
      id: id,
      route: route,
      url: url,
    ),
  );

  Future<bool> cancelAlarm(String id) => invoke(Capabilities.cancelAlarm, id);

  /// Pending alarms of this mini app, soonest first.
  Future<List<ScheduledAlarm>> listAlarms() =>
      invoke(Capabilities.listAlarms, null);

  /// Call while a live WebRTC session is up so the host does not expire
  /// or pause this WebView. Needs the `microphone` permission. Call
  /// `false` when the call ends — that also ends the system call UI.
  Future<void> setCallActive(bool active) =>
      invoke(Capabilities.setCallActive, active);

  /// Rings the lock screen (CallKit / ConnectionService) for an incoming
  /// call this mini app learned about while it is open (WebSocket). Needs
  /// `microphone`. Background ringing is a PushKit / FCM payload; the host
  /// reports that natively.
  Future<void> reportIncomingCall({
    required String callId,
    required String callerName,
    String? handle,
    bool hasVideo = false,
    String? route,
    Map<String, Object?> payload = const {},
  }) => invoke(
    Capabilities.reportIncomingCall,
    IncomingCallRequest(
      callId: callId,
      callerName: callerName,
      handle: handle,
      hasVideo: hasVideo,
      route: route,
      payload: payload,
    ),
  );

  /// Shows an outgoing system call while WebRTC connects.
  Future<void> reportOutgoingCall({
    required String callId,
    required String callerName,
    String? handle,
    bool hasVideo = false,
    String? route,
    Map<String, Object?> payload = const {},
  }) => invoke(
    Capabilities.reportOutgoingCall,
    IncomingCallRequest(
      callId: callId,
      callerName: callerName,
      handle: handle,
      hasVideo: hasVideo,
      route: route,
      payload: payload,
      outgoing: true,
    ),
  );

  Future<void> endCall(String callId) => invoke(Capabilities.endCall, callId);

  Future<void> updateCall(
    String callId, {
    bool? muted,
    bool? held,
    bool? connected,
  }) => invoke(
    Capabilities.updateCall,
    CallUpdate(callId: callId, muted: muted, held: held, connected: connected),
  );

  /// The call that opened this mini app from the lock screen, or null.
  Future<CallInfo?> takePendingCall() =>
      invoke(Capabilities.takePendingCall, null);

  /// Answer / decline / end / mute from the OS call UI.
  Stream<CallActionEvent> get callActions => events
      .where((e) => e is CallActionEvent)
      .map((e) => e as CallActionEvent);

  /// The shell's user changed: the new user id, or null when signed out.
  Stream<String?> get sessionChanges => events
      .where((e) => e is SessionChangedEvent)
      .map((e) => (e as SessionChangedEvent).userId);

  /// Whether this mini app's notifications play a sound: its own switch and
  /// the host's. Notifications arrive either way.
  Future<NotificationSound> notificationSound() =>
      invoke(Capabilities.getNotificationSound, null);

  /// Turns this mini app's notification sounds on or off. The host's own
  /// switch still mutes every app.
  Future<NotificationSound> setNotificationSound(bool enabled) =>
      invoke(Capabilities.setNotificationSound, enabled);

  /// Messages the host passes on, such as realtime pushes from the server.
  /// Give [topic] to receive only that one, e.g. `hostMessages('changed')`.
  Stream<HostMessageEvent> hostMessages([String? topic]) => events
      .where((e) => e is HostMessageEvent && (topic == null || e.topic == topic))
      .map((e) => e as HostMessageEvent);

  /// False when the host closed the mini app but keeps it running, true
  /// when it is reopened.
  Stream<bool> get visibilityChanges => events
      .where((e) => e is VisibilityChangedEvent)
      .map((e) => (e as VisibilityChangedEvent).visible);
}

/// The drafts of one [service] of the mini app.
class DraftStore {
  const DraftStore(this._shell, this.service);

  final ShellService _shell;
  final String service;

  /// Creates or replaces draft [id]. [ttl] deletes it that long after this
  /// save; bump [schemaVersion] when the shape of [data] changes.
  Future<DraftInfo> save(
    String id,
    Map<String, Object?> data, {
    String? title,
    int schemaVersion = 1,
    Duration? ttl,
  }) => _shell.invoke(
    Capabilities.saveDraft,
    SaveDraftRequest(
      service: service,
      id: id,
      data: data,
      title: title,
      schemaVersion: schemaVersion,
      ttl: ttl,
    ),
  );

  /// Null when there is no such draft (or it expired).
  Future<Draft?> get(String id) =>
      _shell.invoke(Capabilities.getDraft, DraftRef(service, id));

  /// Newest first.
  Future<List<DraftInfo>> list() =>
      _shell.invoke(Capabilities.listDrafts, service);

  /// Returns whether a draft was deleted.
  Future<bool> delete(String id) =>
      _shell.invoke(Capabilities.deleteDraft, DraftRef(service, id));

  /// Returns how many drafts were deleted.
  Future<int> clear() => _shell.invoke(Capabilities.clearDrafts, service);
}
