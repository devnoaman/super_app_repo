import 'dart:async';
import 'dart:convert';

import 'package:super_app_dpop/super_app_dpop.dart';
import 'package:http/http.dart' as http;
import 'package:super_app_manager/super_app_manager.dart';

/// Where the super app's own session comes from. In the Gudea app this is
/// the token from the real login (`api_client`'s `TokensManager`), bound to
/// the device key by the proof sent with the login request.
abstract interface class GudeaSessionSource {
  /// The user's current access token, or null when signed out.
  Future<String?> accessToken(String userId);

  /// Called after Gudea answered a plain 401 `invalid_token` for [stale]
  /// (expired, revoked): a fresh token, or null when the user has to sign in.
  Future<String?> renew(String userId, String stale);
}

/// DEV / TEST: signs in with a phone number and password at
/// `POST <api>/auth/login`, with a DPoP proof so the token is bound to
/// [key] (the provider's key). The test Gudea server's demo user is
/// `07700000000` / `demo-password`. [renew] signs in again.
class GudeaPasswordLogin implements GudeaSessionSource {
  GudeaPasswordLogin({
    required this.apiBase,
    required this.phone,
    required this.password,
    required DpopKey key,
    http.Client? client,
  }) : _proofs = DpopProofs(key),
       _http = client ?? http.Client();

  /// e.g. `http://localhost:8081/api/v1`.
  final String apiBase;
  final String phone;
  final String password;
  final DpopProofs _proofs;
  final http.Client _http;

  @override
  Future<String?> accessToken(String userId) async {
    final uri = Uri.parse('$apiBase/auth/login');
    final res = await _http
        .post(
          uri,
          headers: {
            'content-type': 'application/json',
            'dpop': await _proofs.proof('POST', uri),
          },
          body: jsonEncode({'phone': phone, 'password': password}),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    // The UAT login shape: the token is at user.token.
    return (body['user'] as Map?)?['token'] as String?;
  }

  @override
  Future<String?> renew(String userId, String stale) => accessToken(userId);
}

/// Gets mini app sign-in codes and tokens from Gudea, as in "Gudea auth
/// server spec: mini app sign-in".
///
/// The super app's session is DPoP-bound (RFC 9449): every call here sends
/// `Authorization: DPoP <token>` and a `DPoP` header, a short JWT signed with
/// the phone's private key that names the method and URL. A copied token is
/// useless without that key. The app's other endpoints are not touched and
/// keep `Bearer`.
///
/// Pass the hardware key ([DeviceDpopKey], see [loadDeviceKey]); without
/// one an in-memory [SoftwareDpopKey] is used, for tests and the simulator
/// only.
class GudeaAuthProvider implements SuperAppAuthProvider {
  GudeaAuthProvider({
    required this.issuer,
    required this.sessionSource,
    String? apiBase,
    http.Client? client,
    DpopKey? dpopKey,
    this.onSignInNeeded,
    this.upgradeSession,
  }) : apiBase = apiBase ?? '$issuer/api/v1',
       _http = client ?? http.Client(),
       key = dpopKey ?? SoftwareDpopKey() {
    _proofs = DpopProofs(key);
  }

  /// e.g. `http://localhost:8081`.
  final String issuer;

  /// Where the endpoints are; default `<issuer>/api/v1`.
  final String apiBase;

  /// The phone's DPoP key. The session must be bound to this same key.
  final DpopKey key;

  final GudeaSessionSource sessionSource;
  final http.Client _http;
  late final DpopProofs _proofs;

  /// Called when only a new sign-in fixes the session: the device key is
  /// gone (app reinstalled, phone restored), the token cannot be renewed, or
  /// binding failed. The host should show its login screen.
  final void Function(String userId)? onSignInNeeded;

  /// Binds a session issued as plain Bearer (users signed in before DPoP)
  /// to [key], returning the token to use (null or a throw = sign in).
  /// Default: `POST <api>/auth/dpop-bind`. Called at most once per request,
  /// only when Gudea answers 401 with `"dpop_bind_required": true`.
  final Future<String?> Function(String userId, String bearerToken)?
  upgradeSession;

  /// The stored hardware key, or null. Create a new key only right before
  /// a sign-in, since the session is bound to the key it was issued for.
  static Future<DeviceDpopKey?> loadDeviceKey() => DeviceDpopKey.load();

  static const _timeout = Duration(seconds: 10);
  static const superAppClientId = 'gudea-super-app';

  /// The super app's access token, per user id.
  final _sessions = <String, Future<String>>{};

  @override
  Future<AuthCode> authorize(MiniAppAuthGrant grant) async {
    final scope = _scope(grant);
    final body = await _withSession(grant.userId, (token) async {
      await _recordConsent(token, grant, scope);
      return _send(
        'POST',
        '/oauth/mini-app/code',
        token: token,
        json: {
          'client_id': grant.miniApp.id,
          'scope': scope,
          'code_challenge': grant.codeChallenge,
          'code_challenge_method': 'S256',
          'nonce': grant.nonce,
          'origin': _origin(grant.miniApp.url),
        },
      );
    });
    return AuthCode(
      code: body['code'] as String,
      expiresAt: DateTime.now().add(
        Duration(seconds: (body['expires_in'] as num).toInt()),
      ),
      scopes: grant.scopes,
    );
  }

  @override
  Future<AccessToken> accessToken(MiniAppAuthGrant grant) async {
    final scope = grant.scopes.join(' ');
    final body = await _withSession(grant.userId, (token) async {
      await _recordConsent(token, grant, scope);
      return _send(
        'POST',
        '/oauth/token',
        form: {
          'grant_type': 'urn:ietf:params:oauth:grant-type:token-exchange',
          'client_id': superAppClientId,
          'subject_token': token,
          'subject_token_type': 'urn:ietf:params:oauth:token-type:access_token',
          'audience': grant.miniApp.id,
          'scope': scope,
        },
      );
    });
    return AccessToken(
      token: body['access_token'] as String,
      tokenType: body['token_type'] as String? ?? 'Bearer',
      expiresAt: DateTime.now().add(
        Duration(seconds: (body['expires_in'] as num).toInt()),
      ),
      scopes: grant.scopes,
    );
  }

  /// The user already allowed these scopes on the consent sheet; the
  /// server enforces consent, so record it there before asking for a code.
  Future<void> _recordConsent(
    String token,
    MiniAppAuthGrant grant,
    String scope,
  ) => _send(
    'POST',
    '/oauth/mini-app/consent',
    token: token,
    json: {'client_id': grant.miniApp.id, 'scope': scope},
  );

  /// Runs [call] with the user's token.
  ///
  /// - `dpop_bind_required`: bind once, retry once. Still unbound, or the
  ///   bind failed: sign in. No loop.
  /// - plain `invalid_token` (expired, revoked): renew once, retry once.
  /// - a lost device key, a token bound to another key, no token, or no
  ///   renewal: sign in.
  Future<Map<String, dynamic>> _withSession(
    String userId,
    Future<Map<String, dynamic>> Function(String token) call,
  ) async {
    try {
      final token = await _tokenFor(userId);
      try {
        return await call(token);
      } on _NotBound {
        String? bound;
        try {
          bound = await (upgradeSession ?? _bind)(userId, token);
        } on Exception {
          bound = null;
        }
        if (bound == null) throw _signInNeeded(userId);
        _sessions[userId] = Future.value(bound);
        return await call(bound);
      } on ShellException catch (e) {
        if (e.code != ShellErrorCode.unauthenticated) rethrow;
        return await call(await _renew(userId, token));
      }
    } on DeviceKeyException catch (e) {
      if (e.code != DeviceKeyErrorCode.keyLost) {
        throw ShellException(ShellErrorCode.failed, 'Device key: ${e.message}');
      }
      throw _signInNeeded(userId);
    } on _NotBound {
      throw _signInNeeded(userId);
    } on _KeyMismatch {
      throw _signInNeeded(userId);
    }
  }

  ShellException _signInNeeded(String userId) {
    forget(userId);
    onSignInNeeded?.call(userId);
    return const ShellException(
      ShellErrorCode.unauthenticated,
      'Sign in again to continue',
    );
  }

  Future<String> _tokenFor(String userId) =>
      _sessions[userId] ??= _track(userId, () async {
        final token = await sessionSource.accessToken(userId);
        if (token == null) throw _signInNeeded(userId);
        return token;
      }());

  /// A fresh token after [stale] was refused, unless another call already
  /// replaced it.
  Future<String> _renew(String userId, String stale) async {
    final current = _sessions[userId];
    if (current != null && await current != stale) return current;
    return _sessions[userId] = _track(userId, () async {
      final token = await sessionSource.renew(userId, stale);
      if (token == null) throw _signInNeeded(userId);
      return token;
    }());
  }

  /// Default [upgradeSession]: records this key on the Bearer token. Same
  /// token afterwards; a 200 means it is bound.
  Future<String?> _bind(String userId, String token) async {
    final uri = Uri.parse('$apiBase/auth/dpop-bind');
    final res = await _http
        .post(
          uri,
          headers: {
            'authorization': 'Bearer $token',
            'dpop': await _proofs.proof('POST', uri, accessToken: token),
          },
        )
        .timeout(_timeout);
    return res.statusCode == 200 ? token : null;
  }

  /// Forgets a failed token future so the next call starts over.
  Future<String> _track(String userId, Future<String> f) {
    late final Future<String> tracked;
    tracked = f.catchError((Object e) {
      if (identical(_sessions[userId], tracked)) _sessions.remove(userId);
      throw e;
    });
    return tracked;
  }

  /// Drops the cached token, e.g. after the host signs the user out.
  void forget(String userId) => _sessions.remove(userId);

  /// One request. Retries up to twice when no response arrived (connection
  /// failed or timed out), and once when the server refused the proof
  /// itself, so a code is never requested twice after it was issued. Maps
  /// server errors to [ShellException].
  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? json,
    Map<String, String>? form,
  }) async {
    final uri = Uri.parse('$apiBase$path');
    http.Response? res;
    var proofRetried = false;
    for (var attempt = 0; res == null; attempt++) {
      // A fresh proof per attempt: the server refuses a replayed proof.
      final headers = {
        'dpop': await _proofs.proof(method, uri, accessToken: token),
        if (token != null) 'authorization': 'DPoP $token',
        if (json != null) 'content-type': 'application/json',
      };
      try {
        res = await _http
            .post(
              uri,
              headers: headers,
              body: json != null ? jsonEncode(json) : form,
            )
            .timeout(_timeout);
      } on Exception {
        if (attempt >= 2) {
          throw const ShellException(
            ShellErrorCode.failed,
            'Sign-in server unreachable',
          );
        }
        await Future<void>.delayed(
          Duration(milliseconds: 500 * (1 << (2 * attempt))),
        );
        continue;
      }
      final newNonce = _proofs.rememberNonce(uri, res.headers['dpop-nonce']);
      // The server refused the proof itself (clock skew, replay, or it wants
      // a nonce): once more with a fresh proof. Safe: nothing was issued.
      if (!proofRetried && _proofRefused(res, newNonce)) {
        proofRetried = true;
        res = null;
      }
    }
    if (res.statusCode == 204) return const {};
    final Map<String, dynamic> body;
    try {
      body = res.body.isEmpty
          ? {}
          : jsonDecode(res.body) as Map<String, dynamic>;
    } on FormatException {
      throw const ShellException(ShellErrorCode.failed, 'Bad sign-in response');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    // A valid token that has no key yet (signed in before DPoP).
    if (token != null &&
        res.statusCode == 401 &&
        body['dpop_bind_required'] == true) {
      throw const _NotBound();
    }
    final error = '${body['error'] ?? res.statusCode}';
    // Still refused after a fresh proof: the token is bound to another key
    // (e.g. a new key after a reinstall). Only a new sign-in fixes that.
    if (token != null && error == 'invalid_dpop_proof') {
      throw const _KeyMismatch();
    }
    throw ShellException(switch ((res.statusCode, error)) {
      (401, _) => ShellErrorCode.unauthenticated,
      (_, 'consent_required' || 'invalid_scope' || 'invalid_client') =>
        ShellErrorCode.permissionDenied,
      (_, 'invalid_request') => ShellErrorCode.invalidRequest,
      _ => ShellErrorCode.failed,
    }, 'Sign-in server: $error');
  }

  bool _proofRefused(http.Response res, bool newNonce) {
    String? error;
    try {
      final b = jsonDecode(res.body);
      if (b is Map) error = b['error'] as String?;
    } on FormatException {
      // Not JSON: look at the header only.
    }
    if (error == 'use_dpop_nonce' ||
        (res.headers['www-authenticate'] ?? '').contains('use_dpop_nonce')) {
      return newNonce;
    }
    return DpopProofs.isProofRejected(
      res.statusCode,
      wwwAuthenticate: res.headers['www-authenticate'],
      error: error,
    );
  }

  /// `openid` plus the consented scopes, space separated.
  static String _scope(MiniAppAuthGrant grant) =>
      {'openid', ...grant.scopes}.join(' ');

  static String _origin(String url) {
    final u = Uri.parse(url);
    return '${u.scheme}://${u.host}${u.hasPort ? ':${u.port}' : ''}';
  }
}

/// Gudea refused the proof twice for this token: bound to another key.
class _KeyMismatch implements Exception {
  const _KeyMismatch();
}

/// Gudea refused the token because it has no key recorded yet.
class _NotBound implements Exception {
  const _NotBound();
}
