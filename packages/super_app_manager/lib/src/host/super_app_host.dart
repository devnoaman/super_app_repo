/// Identity of the super app embedding mini apps. Set once in `main()`.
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
}
