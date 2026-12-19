/// What a mini app asks the shell to sign it in with.
class AuthRequest {
  const AuthRequest({
    this.scopes = const [],
    this.codeChallenge,
    this.codeChallengeMethod,
    this.nonce,
  });

  /// Must be among the scopes the host's catalog allows for the mini app
  /// (`auth_scopes`). Empty means identity only (the user's id).
  final List<String> scopes;

  /// `authorize` only, required there: the PKCE challenge (RFC 7636) for
  /// this login, `BASE64URL(SHA256(code_verifier))`, 43 characters.
  ///
  /// The mini app's backend creates the verifier, keeps it, and hands the
  /// frontend only this challenge. The identity provider binds the code to
  /// it, so the code can be redeemed only with that verifier: a code that
  /// leaks, or that someone submits to your backend from another browser,
  /// is useless.
  final String? codeChallenge;

  /// `authorize` only. Must be `S256`; `plain` is refused.
  final String? codeChallengeMethod;

  /// `authorize` only, required there: the OpenID Connect nonce your
  /// backend created for this login (16 to 128 URL-safe characters). It
  /// comes back in the ID token; your backend must check it matches.
  final String? nonce;

  Map<String, Object?> toJson() => {
    'scopes': scopes,
    'codeChallenge': ?codeChallenge,
    'codeChallengeMethod': ?codeChallengeMethod,
    'nonce': ?nonce,
  };

  factory AuthRequest.fromJson(Object? json) {
    final map = json is Map ? json : const {};
    String? text(String key) => map[key] is String ? map[key] as String : null;
    return AuthRequest(
      scopes: [for (final s in (map['scopes'] as List?) ?? const []) '$s'],
      codeChallenge: text('codeChallenge'),
      codeChallengeMethod: text('codeChallengeMethod'),
      nonce: text('nonce'),
    );
  }
}

/// A one-time authorization code for the mini app's backend, which
/// exchanges it with the identity provider (server to server) for the
/// user's identity and tokens.
class AuthCode {
  const AuthCode({
    required this.code,
    required this.expiresAt,
    this.scopes = const [],
  });

  final String code;

  /// Codes are short-lived (typically under a minute); send it right away.
  final DateTime expiresAt;
  final List<String> scopes;

  Map<String, Object?> toJson() => {
    'code': code,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
    'scopes': scopes,
  };

  factory AuthCode.fromJson(Object? json) {
    final map = json as Map;
    return AuthCode(
      code: map['code'] as String,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (map['expiresAt'] as num).toInt(),
      ),
      scopes: [for (final s in (map['scopes'] as List?) ?? const []) '$s'],
    );
  }
}

/// A short-lived token, valid only for the mini app's own API.
class AccessToken {
  const AccessToken({
    required this.token,
    required this.expiresAt,
    this.tokenType = 'Bearer',
    this.scopes = const [],
  });

  final String token;
  final String tokenType;
  final DateTime expiresAt;
  final List<String> scopes;

  bool get isExpired => !DateTime.now().isBefore(expiresAt);

  /// `{'Authorization': 'Bearer <token>'}`.
  Map<String, String> get authorizationHeader => {
    'Authorization': '$tokenType $token',
  };

  Map<String, Object?> toJson() => {
    'token': token,
    'tokenType': tokenType,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
    'scopes': scopes,
  };

  factory AccessToken.fromJson(Object? json) {
    final map = json as Map;
    return AccessToken(
      token: map['token'] as String,
      tokenType: map['tokenType'] as String? ?? 'Bearer',
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (map['expiresAt'] as num).toInt(),
      ),
      scopes: [for (final s in (map['scopes'] as List?) ?? const []) '$s'],
    );
  }
}
