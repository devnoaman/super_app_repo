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

    /// Deprecated: use `shell.authorize()` / `shell.getAccessToken()`, which
    /// give each mini app its own short-lived, scoped credentials. This is
    /// the user's full session token, shared with every mini app.
    @Deprecated('Use shell.authorize() or shell.getAccessToken()')
    @Default('')
    String exchangeToken,

    /// Whether the device has a network connection. Set by the host; a
    /// connection doesn't guarantee a server is reachable.
    @Default(true) bool isOnline,
  }) = _AppConfig;

  factory AppConfig.fromJson(Map<String, dynamic> json) =>
      _$AppConfigFromJson(json);
}
