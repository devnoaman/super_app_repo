import 'dart:ui';

import 'package:freezed_annotation/freezed_annotation.dart';

part 'mini_app_entity.freezed.dart';
part 'mini_app_entity.g.dart';

@freezed
abstract class MiniAppEntity with _$MiniAppEntity {
  const factory MiniAppEntity({
    required String id,
    required String name,
    @JsonKey(name: 'logo_url') String? logoUrl,
    String? description,
    required String version,
    @JsonKey(name: 'required_version') required String requiredVersion,
    required String url,

    /// Deprecated: leave unset. When set, the mini app must still send this
    /// key (`verifyApiKey`) before it is shown. The key ships in the mini
    /// app's public JavaScript, so it is not a secret; the bridge's origin
    /// check is what restricts access.
    @JsonKey(name: 'api_key') String? apiKey,
    @JsonKey(name: 'primary_color')
    @ColorConverter()
    required Color primaryColor,
    @JsonKey(name: 'required_permissions')
    required List<String> requiredPermissions,

    /// Scopes the mini app may request with `authorize` / `getAccessToken`
    /// (needs the `auth` permission). The user still consents to them.
    @JsonKey(name: 'auth_scopes') @Default([]) List<String> authScopes,

    /// A packaged build of the mini app. The shell installs it and opens it
    /// from disk when the phone is offline. An online open uses [url].
    OfflineBundle? offline,
  }) = _MiniAppEntity;

  factory MiniAppEntity.fromJson(Map<String, dynamic> json) =>
      _$MiniAppEntityFromJson(json);
}

/// A zip of the mini app's web build, with `index.html` at its root.
@freezed
abstract class OfflineBundle with _$OfflineBundle {
  const factory OfflineBundle({
    required String url,

    /// Identifies the build; a new value makes the shell install it.
    required String version,

    /// Hex SHA-256 of the zip. The bundle is rejected if it doesn't match.
    required String sha256,
  }) = _OfflineBundle;

  factory OfflineBundle.fromJson(Map<String, dynamic> json) =>
      _$OfflineBundleFromJson(json);
}

// Helper to convert hex string color from JSON to a Color object.
class ColorConverter implements JsonConverter<Color, String> {
  const ColorConverter();

  @override
  Color fromJson(String json) {
    return Color(int.parse(json.replaceAll('#', '0xFF')));
  }

  @override
  String toJson(Color object) {
    return '#${object.value.toRadixString(16).substring(2)}';
  }
}
