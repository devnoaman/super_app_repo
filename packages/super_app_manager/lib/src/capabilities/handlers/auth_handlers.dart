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
    final grant = await grantFor(ctx, request);
    return SuperAppAuth.provider!.authorize(grant);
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
    if (!SuperAppConnectivity.isOnline.value) {
      throw const ShellException(ShellErrorCode.failed, '');
    }
    final token = await SuperAppAuth.provider!.accessToken(grant);
    SuperAppAuth.cacheToken(grant, token);
    return token;
  }
}
