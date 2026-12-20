import 'package:super_app_common/super_app_common.dart';

import '../../auth/super_app_auth.dart';
import '../../offline/super_app_connectivity.dart';
import '../../ui/super_app_manager_ui.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

/// Consent prompts in flight, so parallel calls share one sheet.
final _consentPrompts = <String, Future<bool>>{};

/// Resolves who is asking, checks the scopes against the catalog and gets
/// the user's consent (once per mini app and set of scopes).
/// `BASE64URL(SHA256(verifier))` without padding is always 43 characters.
final _s256Challenge = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// URL-safe, long enough not to be guessed, short enough for a JWT claim.
final _nonce = RegExp(r'^[A-Za-z0-9._~-]{16,128}$');

/// Checks the PKCE challenge and nonce `authorize` binds the code to,
/// before any consent sheet or network call. The values are validated here
/// for a clear early error; the identity provider checks them again.
void _checkLoginBinding(AuthRequest request) {
  final method = request.codeChallengeMethod ?? 'S256';
  if (method != 'S256') {
    throw const ShellException(
      ShellErrorCode.invalidRequest,
      'codeChallengeMethod must be S256',
    );
  }
  if (!_s256Challenge.hasMatch(request.codeChallenge ?? '')) {
    throw const ShellException(
      ShellErrorCode.invalidRequest,
      'codeChallenge must be BASE64URL(SHA256(code_verifier)): '
      '43 URL-safe characters, created by your backend',
    );
  }
  if (!_nonce.hasMatch(request.nonce ?? '')) {
    throw const ShellException(
      ShellErrorCode.invalidRequest,
      'nonce must be 16 to 128 URL-safe characters, created by your backend',
    );
  }
}

mixin _Auth {
  Future<MiniAppAuthGrant> grantFor(
    ShellContext ctx,
    AuthRequest request,
  ) async {
    if (SuperAppAuth.provider == null) {
      throw const ShellException(
        ShellErrorCode.notSupported,
        'This Super App has no sign-in provider',
      );
    }
    final app = ctx.miniApp;
    if (app == null) {
      throw const ShellException(
        ShellErrorCode.notSupported,
        'Sign-in through the shell is only available inside the Super App',
      );
    }
    final userId = ctx.config?.userId ?? '';
    if (userId.isEmpty) {
      throw const ShellException(
        ShellErrorCode.unauthenticated,
        'No user is signed in',
      );
    }

    final scopes = {
      for (final s in request.scopes)
        if (s.trim().isNotEmpty) s.trim(),
    }.toList()..sort();
    final extra = scopes.where((s) => !app.authScopes.contains(s)).toList();
    if (extra.isNotEmpty) {
      throw ShellException(
        ShellErrorCode.permissionDenied,
        'Scopes not allowed for this mini app: ${extra.join(', ')}',
      );
    }

    final granted = await SuperAppAuth.consent.granted(userId, app.id);
    if (!granted.containsAll({'', ...scopes})) {
      final key = '$userId\u0000${app.id}\u0000${scopes.join(' ')}';
      final prompt = _consentPrompts[key] ??= () async {
        try {
          final host = await ctx.openContext();
          return await SuperAppManagerUi.of(
            host,
            listen: false,
          ).promptAuthConsent(
            host,
            AuthConsentDetails(miniApp: app, scopes: scopes),
          );
        } finally {
          _consentPrompts.remove(key);
        }
      }();
      if (!await prompt) {
        throw const ShellException(ShellErrorCode.cancelled);
      }
      await SuperAppAuth.consent.grant(userId, app.id, scopes);
    }
    return MiniAppAuthGrant(miniApp: app, userId: userId, scopes: scopes);
  }
}

class AuthorizeHandler extends CapabilityHandler<AuthRequest, AuthCode>
    with _Auth {
  @override
  ShellCapability<AuthRequest, AuthCode> get capability =>
      Capabilities.authorize;

  @override
  Future<AuthCode> handle(ShellContext ctx, AuthRequest request) async {
    _checkLoginBinding(request);
    final grant = await grantFor(ctx, request);
    return SuperAppAuth.provider!.authorize(
      MiniAppAuthGrant(
        miniApp: grant.miniApp,
        userId: grant.userId,
        scopes: grant.scopes,
        codeChallenge: request.codeChallenge,
        nonce: request.nonce,
      ),
    );
  }
}

class GetAccessTokenHandler extends CapabilityHandler<AuthRequest, AccessToken>
    with _Auth {
  @override
  ShellCapability<AuthRequest, AccessToken> get capability =>
      Capabilities.getAccessToken;

  @override
  Future<AccessToken> handle(ShellContext ctx, AuthRequest request) async {
    final grant = await grantFor(ctx, request);
    final cached = SuperAppAuth.cachedToken(grant);
    if (cached != null) return cached;
    // The cached state can be stale (iOS reports "none" for a moment after
    // a network change), so ask the platform again before refusing.
    if (!SuperAppConnectivity.isOnline.value &&
        !await SuperAppConnectivity.check()) {
      throw const ShellException(ShellErrorCode.failed, 'offline');
    }
    final token = await SuperAppAuth.provider!.accessToken(grant);
    SuperAppAuth.cacheToken(grant, token);
    return token;
  }
}
