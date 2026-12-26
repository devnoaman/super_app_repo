class EventsHandler {
  EventsHandler._();
  static const String getConfiguration = "getConfiguration";
  static const String onConfigChanged = "onConfigChanged";

  /// Global the host defines before any page script runs, so a mini app can
  /// tell it is inside a Super App (and not a plain browser) synchronously.
  /// `{protocol, launchRoute}`; `launchRoute` is the route a deep link opened
  /// the mini app at, or null.
  static const String hostMarker = "superAppHost";

  /// JS function the mini app registers; the host calls it with a route
  /// string when a deep link targets the mini app while it is open. Returns
  /// true when handled.
  static const String onNavigate = "onNavigate";

  /// JS function the mini app registers; the host calls it on system back.
  /// Returns true when the mini app popped something on its navigator.
  static const String onBack = "onBack";

  /// JS function the mini app registers; the host calls it with an
  /// `OutboxItem` JSON string when one is sent or fails.
  static const String onOutboxChanged = "onOutboxChanged";

  /// JS function the mini app registers; the host calls it with the new
  /// user id (or null when signed out) when the signed-in user changes.
  static const String onSessionChanged = "onSessionChanged";

  /// JS function the mini app registers; the host calls it with `false`
  /// when the mini app is closed but kept running, and `true` when reopened.
  static const String onVisibilityChanged = "onVisibilityChanged";

  /// JS function the mini app registers; the host calls it with a
  /// `CallActionEvent` JSON string when CallKit / ConnectionService
  /// answers, declines, or ends a call for this mini app.
  static const String onCallAction = "onCallAction";

  /// JS function the mini app registers; the host calls it with a
  /// `HostMessageEvent` JSON string, `{topic, data}`, to pass on something it
  /// learned (for example a realtime push from the server that a request the
  /// mini app shows has changed).
  static const String onHostMessage = "onHostMessage";
  static const String verifyApiKey = "verifyApiKey";

  /// Single entry point for every capability (see `Capabilities`).
  /// Payload: `{op, payload}` JSON; returns a response envelope.
  static const String shellInvoke = "shellInvoke";

  /// JS function the host injects; the page calls it with its vertical
  /// scroll offset in px.
  static const String setScrollOffset = "superAppSetScrollOffset";

  /// Host handler called with `true` / `false` when the page becomes
  /// scrolled / returns to the top.
  static const String onScrollState = "onScrollState";

  /// Host handler called with `{deltaX, deltaY}` per frame while scrolling.
  static const String onScroll = "onScroll";

  /// Host handler called once a Flutter web page has painted its first frame.
  static const String onFirstFrame = "onFirstFrame";

  /// Global the host sets to true at the same moment.
  static const String firstFrameDrawn = "superAppFirstFrameDrawn";
  static const String handlerName = "flutter_inappwebview";
  static const String platformReady = "flutterInAppWebViewPlatformReady";
  static const String openCmera = "openCamera";
  static const String openScanner = "openScanner";
  static const String openLocationPicker = "openLocationPicker";
  static const String onLocationUpdate = "onLocationUpdate";
  // js handlers to transfer data between shell and mini apps
  static const String onPictureTaken = "onPictureTaken";
  static const String onScanResult = "onScanResult";

  static const String onLaunchUriCall = "onLaunchUriCall";
  static const String onLaunchUriResult = "onLaunchUriResult";
  static const String onFileSave = "onFileSave";
  static const String onFileSaveResult = "onFileSaveResult";
  static const String onShare = "onShare";
  static const String onShareResult = "onShareResult";

  // static const String onLocationSet = "onLocationSet";
  // static const String openCmera = "";
  // static const String openCmera = "";
  // static const String openCmera = "";
  // static const String openCmera = "";
  // static const String openCmera = "";
}
