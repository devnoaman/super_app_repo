import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_bridge/super_app_bridge.dart';

const _links = MiniLinks([
  MiniLink('/new', title: 'New request', titleAr: 'طلب جديد'),
  MiniLink('/chats/:id'),
  MiniLink('/team'),
]);

void main() {
  test('a link matches its own path, with a query, fragment or trailing slash', () {
    const link = MiniLink('/new');
    expect(link.matches('/new'), isTrue);
    expect(link.matches('/new?from=home'), isTrue);
    expect(link.matches('/new#top'), isTrue);
    expect(link.matches('/new/'), isTrue);
    expect(link.matches('/news'), isFalse);
    expect(link.matches('/new/extra'), isFalse);
  });

  test('a parameter stands for exactly one segment', () {
    const link = MiniLink('/chats/:id');
    expect(link.matches('/chats/42'), isTrue);
    expect(link.matches('/chats'), isFalse);
    expect(link.matches('/chats/42/files'), isFalse);
    expect(link.sample(), '/chats/x');
  });

  test('only a titled link without parameters can be picked', () {
    expect(const MiniLink('/new', title: 'New').pickable, isTrue);
    expect(const MiniLink('/new').pickable, isFalse);
    expect(const MiniLink('/chats/:id', title: 'Chat').pickable, isFalse);
  });

  test('the app handles its home and its links, and nothing else', () {
    expect(_links.handles('/'), isTrue);
    expect(_links.handles('/new'), isTrue);
    expect(_links.handles('/chats/7?unread=1'), isTrue);
    expect(_links.handles('/settings'), isFalse);
    expect(_links.handles('https://example.com/new'), isFalse);
    expect(_links.handles('//new'), isFalse);
    expect(_links.match('/team')?.path, '/team');
    expect(_links.match('/nope'), isNull);
  });

  test('routes.json lists every link and marks the ones with parameters', () {
    final json = jsonDecode(_links.encode()) as Map<String, dynamic>;
    expect(json['version'], 1);
    final routes = (json['routes'] as List).cast<Map<String, dynamic>>();
    expect(routes.map((route) => route['path']), ['/new', '/chats/:id', '/team']);
    expect(routes[0]['title'], 'New request');
    expect(routes[0]['titleAr'], 'طلب جديد');
    expect(routes[0].containsKey('parameters'), isFalse);
    expect(routes[1]['parameters'], isTrue);
    expect(routes[2].containsKey('title'), isFalse);
    expect(_links.encode().endsWith('\n'), isTrue);
  });
}
