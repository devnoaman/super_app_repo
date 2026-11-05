// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mini_app_entity.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_MiniAppEntity _$MiniAppEntityFromJson(Map<String, dynamic> json) =>
    _MiniAppEntity(
      id: json['id'] as String,
      name: json['name'] as String,
      logoUrl: json['logo_url'] as String?,
      description: json['description'] as String?,
      version: json['version'] as String,
      requiredVersion: json['required_version'] as String,
      url: json['url'] as String,
      apiKey: json['api_key'] as String?,
      primaryColor: const ColorConverter().fromJson(
        json['primary_color'] as String,
      ),
      requiredPermissions: (json['required_permissions'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      authScopes:
          (json['auth_scopes'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      offline: json['offline'] == null
          ? null
          : OfflineBundle.fromJson(json['offline'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$MiniAppEntityToJson(_MiniAppEntity instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'logo_url': instance.logoUrl,
      'description': instance.description,
      'version': instance.version,
      'required_version': instance.requiredVersion,
      'url': instance.url,
      'api_key': instance.apiKey,
      'primary_color': const ColorConverter().toJson(instance.primaryColor),
      'required_permissions': instance.requiredPermissions,
      'auth_scopes': instance.authScopes,
      'offline': instance.offline,
    };

_OfflineBundle _$OfflineBundleFromJson(Map<String, dynamic> json) =>
    _OfflineBundle(
      url: json['url'] as String,
      version: json['version'] as String,
      sha256: json['sha256'] as String,
    );

Map<String, dynamic> _$OfflineBundleToJson(_OfflineBundle instance) =>
    <String, dynamic>{
      'url': instance.url,
      'version': instance.version,
      'sha256': instance.sha256,
    };
