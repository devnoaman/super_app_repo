import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/src/utils/bridge_origin_policy.dart';

JavaScriptHandlerFunctionData _call(String origin, {bool mainFrame = true}) =>
    JavaScriptHandlerFunctionData(
      args: const [],
      origin: WebUri(origin),
      isMainFrame: mainFrame,
      requestUrl: WebUri('$origin/'),
    );

void main() {
  final policy = BridgeOriginPolicy([
    Uri.parse('https://events.example.com/app/?lang=ar'),
    Uri.parse('http://localhost:55414/'),
    Uri.parse('miniapp://a1b2c3/'),
  ]);

  test('reduces sources to origins', () {
    expect(policy.origins, {
      'https://events.example.com',
      'http://localhost:55414',
      'miniapp://a1b2c3',
    });
  });

  test('allows the main frame of an allowed origin', () {
    expect(policy.allows(_call('https://events.example.com')), isTrue);
    expect(policy.allows(_call('http://localhost:55414')), isTrue);
    expect(policy.allows(_call('miniapp://a1b2c3')), isTrue);
  });

  test('rejects sub-frames, other hosts, schemes and ports', () {
    expect(
      policy.allows(_call('https://events.example.com', mainFrame: false)),
      isFalse,
    );
    expect(policy.allows(_call('https://evil.example.com')), isFalse);
    expect(policy.allows(_call('http://events.example.com')), isFalse);
    expect(policy.allows(_call('http://localhost:8080')), isFalse);
  });

  test('patterns are anchored and escaped', () {
    for (final pattern in policy.patterns) {
      final re = RegExp(pattern);
      expect(
        re.hasMatch('https://events.example.com'),
        pattern.contains('events'),
      );
      expect(re.hasMatch('https://events.example.com.evil.io'), isFalse);
      expect(re.hasMatch('https://eventsXexample.com'), isFalse);
      expect(re.hasMatch('https://x.io/?https://events.example.com'), isFalse);
    }
  });

  test('pushes check the page they run in', () {
    final source = policy.guard('fn(1)');
    expect(source, endsWith('&&(fn(1))'));
    for (final origin in policy.origins) {
      expect(source, contains('==="$origin"'));
    }
  });

  test('default ports normalise away', () {
    expect(
      BridgeOriginPolicy.originOf(Uri.parse('https://events.example.com:443/')),
      'https://events.example.com',
    );
  });
}
