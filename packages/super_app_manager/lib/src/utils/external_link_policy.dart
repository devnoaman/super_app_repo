/// Decides whether a navigation inside a mini app's WebView stays in the mini
/// app or leaves it (and should be confirmed and opened externally).
class ExternalLinkPolicy {
  const ExternalLinkPolicy(this.miniAppUri, {this.localOrigin});

  final Uri miniAppUri;

  /// Where an installed offline bundle is served from, if it is.
  final Uri? localOrigin;

  static const _inPageSchemes = {'about', 'data', 'blob', 'javascript'};

  bool isExternal(Uri target) {
    final scheme = target.scheme.toLowerCase();
    if (scheme.isEmpty || _inPageSchemes.contains(scheme)) return false;
    final local = localOrigin;
    if (local != null &&
        scheme == local.scheme &&
        target.host.toLowerCase() == local.host) {
      return false;
    }
    if (scheme != 'http' && scheme != 'https') return true;

    final host = target.host.toLowerCase();
    final appHost = miniAppUri.host.toLowerCase();
    // Leaving https for http on the same host would drop the encryption.
    if (scheme == 'http' && miniAppUri.isScheme('https')) return true;
    return host != appHost && !host.endsWith('.$appHost');
  }
}
