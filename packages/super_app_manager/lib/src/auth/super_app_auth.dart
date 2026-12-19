import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:async';

import 'package:super_app_common/super_app_common.dart';

import '../mini_app_entity/mini_app_entity.dart';
import 'auth_consent_store.dart';

/// What the host's identity provider is asked for: credentials for one
/// mini app, for one user, limited to [scopes].
class MiniAppAuthGrant {
  const MiniAppAuthGrant({
    required this.miniApp,
    required this.userId,
    required this.scopes,
    this.codeChallenge,
    this.nonce,
  });

  final MiniAppEntity miniApp;
  final String userId;

  /// Already checked against the catalog's `auth_scopes` and consented to.
  final List<String> scopes;

  /// [SuperAppAuthProvider.authorize] only, always set there: the S256 PKCE
  /// challenge from the mini app's backend, already format-checked. Send it
  /// to the identity provider as `code_challenge` with
  /// `code_challenge_method=S256` so the code is bound to it.
  final String? codeChallenge;

  /// [SuperAppAuthProvider.authorize] only, always set there: send it as
  /// `nonce` so the identity provider puts it in the ID token.
  final String? nonce;
}

/// The host's link to its identity provider. Implement it with your IdP's
/// endpoints, using the session the user signed in to the host with:
///
/// - [authorize]: an OAuth authorization code for the mini app's client
///   (`client_id` = the mini app), bound to the grant's PKCE
///   `codeChallenge` and `nonce`, which its backend redeems with the
///   matching verifier. Never send the user id: the identity provider takes
///   the user from the host's session.
/// - [accessToken]: a token whose audience is the mini app's API, e.g. via
///   OAuth token exchange (RFC 8693).
///
/// Throw a [ShellException] to report a specific error to the mini app.
abstract class SuperAppAuthProvider {
  Future<AuthCode> authorize(MiniAppAuthGrant grant);
  Future<AccessToken> accessToken(MiniAppAuthGrant grant);
}

/// Host-side sign-in setup for mini apps:
///
/// ```dart
/// SuperAppAuth.provider = MyIdpAuthProvider();
/// await SuperAppHost.signOut(user.id); // on sign-out / account switch
/// ```
///
/// Open mini apps are told about user changes (`SessionChangedEvent`)
/// when the `userId` in the config passed to `MiniAppHostScreen` changes.
abstract final class SuperAppAuth {
  /// Null: `authorize` / `getAccessToken` fail with `notSupported`.
  static SuperAppAuthProvider? provider;

  /// Which scopes each user allowed for each mini app.
  // sqflite has no web database: the web build (dev only) keeps this in memory.
  static AuthConsentStore consent = kIsWeb
      ? InMemoryAuthConsentStore()
      : SqliteAuthConsentStore();

  /// Tokens are reused until this long before they expire.
  static Duration refreshMargin = const Duration(seconds: 60);

  static final Map<String, AccessToken> _tokens = {};

  /// Drops cached tokens, for one user or all. [SuperAppHost.signOut]
  /// already does this.
  static void clearTokens({String? userId}) {
    if (userId == null) {
      _tokens.clear();
    } else {
      _tokens.removeWhere((key, _) => key.startsWith('$userId\u0000'));
    }
  }

  static String _key(MiniAppAuthGrant g) =>
      '${g.userId}\u0000${g.miniApp.id}\u0000${g.scopes.join(' ')}';

  static AccessToken? cachedToken(MiniAppAuthGrant grant) {
    final token = _tokens[_key(grant)];
    if (token == null) return null;
    if (DateTime.now().add(refreshMargin).isBefore(token.expiresAt)) {
      return token;
    }
    _tokens.remove(_key(grant));
    return null;
  }

  static void cacheToken(MiniAppAuthGrant grant, AccessToken token) =>
      _tokens[_key(grant)] = token;
}
