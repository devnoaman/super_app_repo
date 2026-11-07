import '../keep_alive/super_app_keep_alive.dart';

/// Marks a mini app as being in a live call so keep-alive does not expire
/// or pause its WebView. Incoming ringing is [SuperAppCalls] (CallKit /
/// PushKit / ConnectionService).
///
/// Mini apps call `shell.setCallActive(true)` when the call starts and
/// `false` when it ends. [SuperAppHost.signOut] clears every session.
abstract final class SuperAppCallSession {
  /// Whether [miniAppId] currently holds the WebView for a call.
  static bool isActive(String miniAppId) => KeepAliveRegistry.isHeld(miniAppId);

  static void setActive(String miniAppId, bool active) {
    if (active) {
      KeepAliveRegistry.hold(miniAppId);
    } else {
      KeepAliveRegistry.releaseHold(miniAppId);
    }
  }

  /// Drops every hold. Parked WebViews then follow normal keep-alive expiry.
  static void clear() => KeepAliveRegistry.releaseAllHolds();
}
