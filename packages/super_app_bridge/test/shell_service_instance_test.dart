import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_bridge/super_app_bridge.dart';

class _FakeShell extends Fake implements ShellService {}

void main() {
  test('instance explains how to initialize before registration', () {
    expect(ShellService.maybeInstance, isNull);
    expect(
      () => ShellService.instance,
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('getShellService'),
        ),
      ),
    );
  });

  test('getShellService registers the instance', () {
    final service = getShellService();
    expect(ShellService.instance, same(service));
  });

  test('instance can be replaced, e.g. with a fake', () {
    final fake = _FakeShell();
    ShellService.instance = fake;
    expect(ShellService.instance, same(fake));
    expect(ShellService.maybeInstance, same(fake));
  });
}
