import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_app_manager/super_app_manager.dart';

/// The single source of truth for the [AppConfig] shared with mini apps.
///
/// Any change here is pushed live to open mini apps by `MiniAppHostScreen`.
class AppConfigNotifier extends Notifier<AppConfig> {
  @override
  AppConfig build() => AppConfig(
    userId: '123456',
    theme: 'light',
    apiEndpoint: 'apiEndpoint',
    deviceLocale: 'en',
    topSafeArea: 16,
  );

  void toggleTheme() =>
      state = state.copyWith(theme: state.isDark ? 'light' : 'dark');

  void setLocale(String locale) => state = state.copyWith(deviceLocale: locale);

  /// Signs another user in (empty: signed out). Open mini apps get a
  /// `SessionChangedEvent`; the previous user's session is dropped.
  Future<void> setUser(String userId) async {
    if (userId == state.userId) return;
    await SuperAppHost.signOut(state.userId);
    state = state.copyWith(userId: userId);
  }

  /// For mini apps that still read the deprecated `exchangeToken`.
  // ignore: deprecated_member_use
  void setExchangeToken(String token) =>
      state = state.copyWith(exchangeToken: token);
}

final appConfigProvider = NotifierProvider<AppConfigNotifier, AppConfig>(
  AppConfigNotifier.new,
);

extension AppConfigFlutterX on AppConfig {
  bool get isDark => theme == 'dark';

  ThemeMode get themeMode => isDark ? ThemeMode.dark : ThemeMode.light;
}
