import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_config.freezed.dart';
part 'app_config.g.dart';

@freezed
abstract class AppConfig with _$AppConfig {
  const factory AppConfig({
    required String userId,
    @Default("dark") String? theme,
    required String apiEndpoint,
    @Default("en_US") String? deviceLocale,
    double? topSafeArea,

    /// Device bottom inset, in logical pixels. The host sends this when the
    /// WebView itself is not padded, so a mini app's bottom bar can paint
    /// into the home-indicator area and keep its contents above it.
    @Default(0) double bottomSafeArea,

    /// Deprecated: use `shell.authorize()` / `shell.getAccessToken()`, which
    /// give each mini app its own short-lived, scoped credentials. This is
    /// the user's full session token, shared with every mini app.
    @Deprecated('Use shell.authorize() or shell.getAccessToken()')
    @Default('')
    String exchangeToken,

    /// Whether the device has a network connection. Set by the host; a
    /// connection doesn't guarantee a server is reachable.
    @Default(true) bool isOnline,

    /// In-app path the host opened this mini app at, such as `/new`.
    String? launchRoute,
  }) = _AppConfig;

  factory AppConfig.fromJson(Map<String, dynamic> json) =>
      _$AppConfigFromJson(json);
}
