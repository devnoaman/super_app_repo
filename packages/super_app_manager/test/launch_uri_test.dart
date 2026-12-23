import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/capabilities/handlers/launch_uri_handler.dart';
import 'package:super_app_manager/src/utils/launch_uri_policy.dart';
import 'package:super_app_manager/super_app_manager.dart';

final _app = MiniAppEntity(
  id: 'shop',
  name: 'Shop',
  url: 'https://shop.example.com',
  version: '1.0.0',
  requiredVersion: '1.0.0',
  requiredPermissions: const ['uri'],
  primaryColor: Colors.teal,
);

void main() {
  LaunchUriDecision decide(String uri) =>
      LaunchUriPolicy.decide(Uri.parse(uri));

  test('ordinary links open', () {
    for (final uri in [
      'https://example.com',
      'tel:+9647700000000',
      'mailto:a@b.c',
      'geo:33.3,44.4',
    ]) {
      expect(decide(uri), LaunchUriDecision.open, reason: uri);
    }
  });

  test('other apps and mini apps need a yes', () {
    for (final uri in [
      'whatsapp://send?text=hi',
      '${SuperAppHost.deepLinkScheme}://m/bank/transfer',
      '${SuperAppHost.deepLinkScheme}://anything',
    ]) {
      expect(decide(uri), LaunchUriDecision.confirm, reason: uri);
    }
  });

  test('code, files and intents never open', () {
    for (final uri in [
      'javascript:alert(1)',
      'JAVASCRIPT:alert(1)',
      'data:text/html,hi',
      'file:///etc/hosts',
      'content://sms',
      'intent://x#Intent;end',
      '/relative',
    ]) {
      expect(decide(uri), LaunchUriDecision.refuse, reason: uri);
    }
  });

  test('the handler launches only what is allowed', () async {
    final launched = <Uri>[];
    final handler = LaunchUriHandler(
      launch: (uri) async {
        launched.add(uri);
        return true;
      },
    );
    final ctx = ShellContext(miniApp: _app);
    final page = Uri.parse('https://example.com');
    expect(await handler.handle(ctx, page), isTrue);
    await expectLater(
      handler.handle(ctx, Uri.parse('file:///etc/hosts')),
      throwsA(
        isA<ShellException>().having(
          (e) => e.code,
          'code',
          ShellErrorCode.permissionDenied,
        ),
      ),
    );
    expect(launched, [page]);
  });

  test('only https is secure, except http in debug', () {
    bool secure(String url, {bool debug = false}) =>
        isSecureUrl(Uri.tryParse(url), debug: debug);
    expect(secure('https://example.com'), isTrue);
    expect(secure('http://example.com'), isFalse);
    expect(secure('http://localhost:55414', debug: true), isTrue);
    expect(secure('file:///x', debug: true), isFalse);
    expect(secure('', debug: true), isFalse);
  });
}
