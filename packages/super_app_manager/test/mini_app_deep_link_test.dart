import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/src/deep_links/mini_app_deep_link.dart';
import 'package:super_app_manager/src/host/super_app_host.dart';

MiniAppDeepLink? _parse(String link) => MiniAppDeepLink.parse(
  Uri.parse(link),
  hosts: const {'app.example.com'},
);

void main() {
  group('parse', () {
    test('custom scheme with a route', () {
      expect(
        _parse('superapp://m/events/settings?tab=privacy#top'),
        const MiniAppDeepLink('events', '/settings?tab=privacy#top'),
      );
    });

    test('nested route and encoded segments', () {
      expect(
        _parse('superapp://m/events/orders/42/a%20b'),
        const MiniAppDeepLink('events', '/orders/42/a%20b'),
      );
    });

    test('no route opens the start page', () {
      expect(_parse('superapp://m/events'), const MiniAppDeepLink('events'));
      expect(_parse('superapp://m/events/'), const MiniAppDeepLink('events'));
    });

    test('query without a path keeps the query', () {
      expect(
        _parse('superapp://m/events?ref=sms'),
        const MiniAppDeepLink('events', '/?ref=sms'),
      );
    });

    test('universal link on an allowed host', () {
      expect(
        _parse('https://app.example.com/m/events/settings'),
        const MiniAppDeepLink('events', '/settings'),
      );
    });

    test('rejects other schemes, hosts and shapes', () {
      expect(_parse('superapp://x/events/settings'), isNull);
      expect(_parse('superapp://m/'), isNull);
      expect(_parse('other://m/events'), isNull);
      expect(_parse('https://evil.example.com/m/events'), isNull);
      expect(_parse('https://app.example.com/events'), isNull);
      expect(_parse('http://app.example.com/m/events'), isNull);
    });

    test('Home Screen shortcut is not a mini-app route', () {
      expect(
        _parse('superapp://s/events'),
        const MiniAppDeepLink.shortcut('events'),
      );
      expect(
        _parse('superapp://s/events/profile'),
        const MiniAppDeepLink.shortcut('events'),
      );
      final shortcut = _parse('superapp://s/events/profile')!;
      expect(shortcut.fromShortcut, isTrue);
      expect(shortcut.route, isNull);
      expect(shortcut, isNot(const MiniAppDeepLink('events')));
      expect(_parse('superapp://s/'), isNull);
      expect(_parse('https://app.example.com/s/events'), isNull);
    });

    test('shortcutUri uses the s host', () {
      expect(
        MiniAppDeepLink.shortcutUri('events').toString(),
        'superapp://s/events',
      );
      expect(
        MiniAppDeepLink.parse(MiniAppDeepLink.shortcutUri('a b')),
        const MiniAppDeepLink.shortcut('a b'),
      );
    });

    test('an embedded URL stays a path', () {
      final link = _parse('superapp://m/events/https://evil.com/x')!;
      expect(link.route, startsWith('/https'));
      expect(Uri.parse(link.route!).hasAuthority, isFalse);
    });

    test('defaults to SuperAppHost scheme and hosts', () {
      addTearDown(() {
        SuperAppHost.deepLinkScheme = 'superapp';
        SuperAppHost.deepLinkHosts = const {};
      });
      SuperAppHost.deepLinkScheme = 'acmebank';
      SuperAppHost.deepLinkHosts = {'acmebank.com'};

      expect(
        MiniAppDeepLink.parse(Uri.parse('acmebank://m/events/settings')),
        const MiniAppDeepLink('events', '/settings'),
      );
      expect(
        MiniAppDeepLink.parse(Uri.parse('https://acmebank.com/m/events')),
        const MiniAppDeepLink('events'),
      );
      expect(MiniAppDeepLink.parse(Uri.parse('superapp://m/events')), isNull);
    });
  });

  group('normalizeRoute', () {
    test('accepts in-app paths', () {
      expect(MiniAppDeepLink.normalizeRoute('/settings'), '/settings');
      expect(MiniAppDeepLink.normalizeRoute(' /a?b=1#c '), '/a?b=1#c');
    });

    test('rejects URLs and tricks', () {
      for (final bad in [
        null,
        '',
        'settings',
        '//evil.com/x',
        'https://evil.com',
        'javascript:alert(1)',
        '/\\evil.com',
        '/a\nb',
        '/${'x' * MiniAppDeepLink.maxRouteLength}',
      ]) {
        expect(MiniAppDeepLink.normalizeRoute(bad), isNull, reason: '$bad');
      }
    });
  });
}
