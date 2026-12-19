import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/super_app_manager.dart';

void main() {
  test('numeric segments, missing parts are zero', () {
    expect(compareAppVersions('1.4.0', '1.0.0'), greaterThan(0));
    expect(compareAppVersions('1.0.0', '1.4.0'), lessThan(0));
    expect(compareAppVersions('1.0.0', '1.0.0'), 0);
    expect(compareAppVersions('1.0', '1.0.0'), 0);
    expect(compareAppVersions('0.0.0-dev', '0.0.0'), 0);
  });

  test('meetsRequiredVersion compares catalog version to required_version', () {
    MiniAppEntity app(String version, String required) => MiniAppEntity(
      id: 'events',
      name: 'Events',
      url: 'https://events.example.com',
      version: version,
      requiredVersion: required,
      requiredPermissions: const [],
      primaryColor: Colors.teal,
    );

    expect(app('1.4.0', '1.0.0').meetsRequiredVersion, isTrue);
    expect(app('1.0.0', '1.0.0').meetsRequiredVersion, isTrue);
    expect(app('0.9.0', '1.0.0').meetsRequiredVersion, isFalse);
    expect(app('1.0.0', '').meetsRequiredVersion, isTrue);
  });
}
