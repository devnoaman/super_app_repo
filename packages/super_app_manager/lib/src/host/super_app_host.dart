import '../alarms/super_app_alarms.dart';
import '../auth/super_app_auth.dart';
import '../drafts/super_app_drafts.dart';
import '../keep_alive/super_app_keep_alive.dart';
import '../media/super_app_call_session.dart';
import '../media/super_app_calls.dart';
import '../outbox/super_app_outbox.dart';
import '../permissions/super_app_permissions.dart';

/// Identity of the super app embedding mini apps. Set once in `main()`.
/// Call [signOut] when the user signs out or switches accounts.
///
/// Several super apps built on this package can be installed on one device,
/// so each needs its own [deepLinkScheme] (and ideally [deepLinkHosts]).
abstract final class SuperAppHost {
  /// Stable id of this super app, e.g. its bundle id `com.acme.bank`.
  /// Mini apps read it as `ShellService.hostId`.
  static String? id;

  /// Custom URL scheme for mini app links (`<scheme>://m/<id>/<route>`).
  /// Must match the scheme registered in `Info.plist` and
  /// `AndroidManifest.xml`, and must not be shared with another app: iOS
  /// gives no chooser when two apps claim a scheme.
  static String deepLinkScheme = 'superapp';

  /// Domains whose `https://<host>/m/<id>/...` links this app handles as
  /// verified universal links / app links.
  static Set<String> deepLinkHosts = const {};

  /// Drops this user's mini-app session: parked WebViews, native calls,
  /// call holds, cached tokens, consent, drafts, outbox, and scheduled
  /// alarms. Call once on sign-out or account switch, then update
  /// `AppConfig.userId`.
  static Future<void> signOut(String userId) async {
    await SuperAppCalls.endAll();
    SuperAppCallSession.clear();
    await SuperAppKeepAlive.clear();
    SuperAppAuth.clearTokens(userId: userId);
    await Future.wait([
      SuperAppAuth.consent.revoke(userId),
      SuperAppPermissions.consent.revoke(userId),
      SuperAppDrafts.storage.clear(userId: userId),
      SuperAppOutbox.storage.clear(userId: userId),
      SuperAppAlarms.clear(userId: userId),
    ]);
  }
}
