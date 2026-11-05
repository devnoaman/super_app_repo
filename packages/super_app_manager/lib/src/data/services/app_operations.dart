import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:super_app_common/super_app_common.dart';

import '../../capabilities/shell_context.dart';

/// Shell helpers for mini apps running standalone (no host).
///
/// Native operations (camera, share, ...) live in `CapabilityHandler`s and
/// run through `CapabilityRegistry`.
class AppOperations {
  AppOperations._();

  @Deprecated('Use ShellContext.navigatorKey')
  static GlobalKey<NavigatorState>? get navigatorKey =>
      ShellContext.navigatorKey;

  @Deprecated('Use ShellContext.navigatorKey')
  static set navigatorKey(GlobalKey<NavigatorState>? key) =>
      ShellContext.navigatorKey = key;

  /// Config for a mini app running standalone (no host). Override any value
  /// with `--dart-define-from-file=dev_config.json` (see `dev_config.example.json`).
  static Future<AppConfig> getConfiguration() async {
    const userId = String.fromEnvironment(
      'DEV_USER_ID',
      defaultValue: 'mobile-user',
    );
    const theme = String.fromEnvironment('DEV_THEME', defaultValue: 'light');
    const apiEndpoint = String.fromEnvironment(
      'DEV_API_ENDPOINT',
      defaultValue: 'https://api.gudea.com',
    );
    const locale = String.fromEnvironment('DEV_LOCALE');
    const exchangeToken = String.fromEnvironment('DEV_EXCHANGE_TOKEN');
    return AppConfig(
      userId: userId,
      theme: theme,
      apiEndpoint: apiEndpoint,
      deviceLocale: locale.isEmpty
          ? Platform.localeName.split('_').first
          : locale,
      // For mini apps that still read it while running standalone.
      // ignore: deprecated_member_use
      exchangeToken: exchangeToken,
    );
  }
}
