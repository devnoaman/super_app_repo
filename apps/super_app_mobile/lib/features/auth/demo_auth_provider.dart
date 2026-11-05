import 'dart:convert';
import 'dart:math';

import 'package:super_app_manager/super_app_manager.dart';

/// Stand-in for the real identity provider: issues random, opaque codes
/// and tokens that no backend accepts. Replace it with calls to your IdP's
/// authorization and token-exchange endpoints, authenticated with the
/// host's own session.
class DemoAuthProvider implements SuperAppAuthProvider {
  final _random = Random.secure();

  String _opaque(String prefix) =>
      '$prefix.${base64Url.encode([for (var i = 0; i < 24; i++) _random.nextInt(256)]).replaceAll('=', '')}';

  @override
  Future<AuthCode> authorize(MiniAppAuthGrant grant) async => AuthCode(
    code: _opaque('demo-code'),
    expiresAt: DateTime.now().add(const Duration(seconds: 60)),
    scopes: grant.scopes,
  );

  @override
  Future<AccessToken> accessToken(MiniAppAuthGrant grant) async => AccessToken(
    token: _opaque('demo-token'),
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    scopes: grant.scopes,
  );
}
