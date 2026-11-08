// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'mini_app_entity.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$MiniAppEntity {

 String get id; String get name;@JsonKey(name: 'logo_url') String? get logoUrl; String? get description; String get version;@JsonKey(name: 'required_version') String get requiredVersion; String get url;/// Deprecated: leave unset. When set, the mini app must still send this
/// key (`verifyApiKey`) before it is shown. The key ships in the mini
/// app's public JavaScript, so it is not a secret; the bridge's origin
/// check is what restricts access.
@JsonKey(name: 'api_key') String? get apiKey;@JsonKey(name: 'primary_color')@ColorConverter() Color get primaryColor;@JsonKey(name: 'required_permissions') List<String> get requiredPermissions;/// Scopes the mini app may request with `authorize` / `getAccessToken`
/// (needs the `auth` permission). The user still consents to them.
@JsonKey(name: 'auth_scopes') List<String> get authScopes;/// A packaged build of the mini app. The shell installs it and opens it
/// from disk when the phone is offline. An online open uses [url].
 OfflineBundle? get offline;
/// Create a copy of MiniAppEntity
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MiniAppEntityCopyWith<MiniAppEntity> get copyWith => _$MiniAppEntityCopyWithImpl<MiniAppEntity>(this as MiniAppEntity, _$identity);

  /// Serializes this MiniAppEntity to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MiniAppEntity&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.logoUrl, logoUrl) || other.logoUrl == logoUrl)&&(identical(other.description, description) || other.description == description)&&(identical(other.version, version) || other.version == version)&&(identical(other.requiredVersion, requiredVersion) || other.requiredVersion == requiredVersion)&&(identical(other.url, url) || other.url == url)&&(identical(other.apiKey, apiKey) || other.apiKey == apiKey)&&(identical(other.primaryColor, primaryColor) || other.primaryColor == primaryColor)&&const DeepCollectionEquality().equals(other.requiredPermissions, requiredPermissions)&&const DeepCollectionEquality().equals(other.authScopes, authScopes)&&(identical(other.offline, offline) || other.offline == offline));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,logoUrl,description,version,requiredVersion,url,apiKey,primaryColor,const DeepCollectionEquality().hash(requiredPermissions),const DeepCollectionEquality().hash(authScopes),offline);

@override
String toString() {
  return 'MiniAppEntity(id: $id, name: $name, logoUrl: $logoUrl, description: $description, version: $version, requiredVersion: $requiredVersion, url: $url, apiKey: $apiKey, primaryColor: $primaryColor, requiredPermissions: $requiredPermissions, authScopes: $authScopes, offline: $offline)';
}


}

/// @nodoc
abstract mixin class $MiniAppEntityCopyWith<$Res>  {
  factory $MiniAppEntityCopyWith(MiniAppEntity value, $Res Function(MiniAppEntity) _then) = _$MiniAppEntityCopyWithImpl;
@useResult
$Res call({
 String id, String name,@JsonKey(name: 'logo_url') String? logoUrl, String? description, String version,@JsonKey(name: 'required_version') String requiredVersion, String url,@JsonKey(name: 'api_key') String? apiKey,@JsonKey(name: 'primary_color')@ColorConverter() Color primaryColor,@JsonKey(name: 'required_permissions') List<String> requiredPermissions,@JsonKey(name: 'auth_scopes') List<String> authScopes, OfflineBundle? offline
});


$OfflineBundleCopyWith<$Res>? get offline;

}
/// @nodoc
class _$MiniAppEntityCopyWithImpl<$Res>
    implements $MiniAppEntityCopyWith<$Res> {
  _$MiniAppEntityCopyWithImpl(this._self, this._then);

  final MiniAppEntity _self;
  final $Res Function(MiniAppEntity) _then;

/// Create a copy of MiniAppEntity
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? logoUrl = freezed,Object? description = freezed,Object? version = null,Object? requiredVersion = null,Object? url = null,Object? apiKey = freezed,Object? primaryColor = null,Object? requiredPermissions = null,Object? authScopes = null,Object? offline = freezed,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,logoUrl: freezed == logoUrl ? _self.logoUrl : logoUrl // ignore: cast_nullable_to_non_nullable
as String?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,requiredVersion: null == requiredVersion ? _self.requiredVersion : requiredVersion // ignore: cast_nullable_to_non_nullable
as String,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,apiKey: freezed == apiKey ? _self.apiKey : apiKey // ignore: cast_nullable_to_non_nullable
as String?,primaryColor: null == primaryColor ? _self.primaryColor : primaryColor // ignore: cast_nullable_to_non_nullable
as Color,requiredPermissions: null == requiredPermissions ? _self.requiredPermissions : requiredPermissions // ignore: cast_nullable_to_non_nullable
as List<String>,authScopes: null == authScopes ? _self.authScopes : authScopes // ignore: cast_nullable_to_non_nullable
as List<String>,offline: freezed == offline ? _self.offline : offline // ignore: cast_nullable_to_non_nullable
as OfflineBundle?,
  ));
}
/// Create a copy of MiniAppEntity
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$OfflineBundleCopyWith<$Res>? get offline {
    if (_self.offline == null) {
    return null;
  }

  return $OfflineBundleCopyWith<$Res>(_self.offline!, (value) {
    return _then(_self.copyWith(offline: value));
  });
}
}


/// Adds pattern-matching-related methods to [MiniAppEntity].
extension MiniAppEntityPatterns on MiniAppEntity {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MiniAppEntity value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MiniAppEntity() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MiniAppEntity value)  $default,){
final _that = this;
switch (_that) {
case _MiniAppEntity():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MiniAppEntity value)?  $default,){
final _that = this;
switch (_that) {
case _MiniAppEntity() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name, @JsonKey(name: 'logo_url')  String? logoUrl,  String? description,  String version, @JsonKey(name: 'required_version')  String requiredVersion,  String url, @JsonKey(name: 'api_key')  String? apiKey, @JsonKey(name: 'primary_color')@ColorConverter()  Color primaryColor, @JsonKey(name: 'required_permissions')  List<String> requiredPermissions, @JsonKey(name: 'auth_scopes')  List<String> authScopes,  OfflineBundle? offline)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MiniAppEntity() when $default != null:
return $default(_that.id,_that.name,_that.logoUrl,_that.description,_that.version,_that.requiredVersion,_that.url,_that.apiKey,_that.primaryColor,_that.requiredPermissions,_that.authScopes,_that.offline);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name, @JsonKey(name: 'logo_url')  String? logoUrl,  String? description,  String version, @JsonKey(name: 'required_version')  String requiredVersion,  String url, @JsonKey(name: 'api_key')  String? apiKey, @JsonKey(name: 'primary_color')@ColorConverter()  Color primaryColor, @JsonKey(name: 'required_permissions')  List<String> requiredPermissions, @JsonKey(name: 'auth_scopes')  List<String> authScopes,  OfflineBundle? offline)  $default,) {final _that = this;
switch (_that) {
case _MiniAppEntity():
return $default(_that.id,_that.name,_that.logoUrl,_that.description,_that.version,_that.requiredVersion,_that.url,_that.apiKey,_that.primaryColor,_that.requiredPermissions,_that.authScopes,_that.offline);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name, @JsonKey(name: 'logo_url')  String? logoUrl,  String? description,  String version, @JsonKey(name: 'required_version')  String requiredVersion,  String url, @JsonKey(name: 'api_key')  String? apiKey, @JsonKey(name: 'primary_color')@ColorConverter()  Color primaryColor, @JsonKey(name: 'required_permissions')  List<String> requiredPermissions, @JsonKey(name: 'auth_scopes')  List<String> authScopes,  OfflineBundle? offline)?  $default,) {final _that = this;
switch (_that) {
case _MiniAppEntity() when $default != null:
return $default(_that.id,_that.name,_that.logoUrl,_that.description,_that.version,_that.requiredVersion,_that.url,_that.apiKey,_that.primaryColor,_that.requiredPermissions,_that.authScopes,_that.offline);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _MiniAppEntity implements MiniAppEntity {
  const _MiniAppEntity({required this.id, required this.name, @JsonKey(name: 'logo_url') this.logoUrl, this.description, required this.version, @JsonKey(name: 'required_version') required this.requiredVersion, required this.url, @JsonKey(name: 'api_key') this.apiKey, @JsonKey(name: 'primary_color')@ColorConverter() required this.primaryColor, @JsonKey(name: 'required_permissions') required final  List<String> requiredPermissions, @JsonKey(name: 'auth_scopes') final  List<String> authScopes = const [], this.offline}): _requiredPermissions = requiredPermissions,_authScopes = authScopes;
  factory _MiniAppEntity.fromJson(Map<String, dynamic> json) => _$MiniAppEntityFromJson(json);

@override final  String id;
@override final  String name;
@override@JsonKey(name: 'logo_url') final  String? logoUrl;
@override final  String? description;
@override final  String version;
@override@JsonKey(name: 'required_version') final  String requiredVersion;
@override final  String url;
/// Deprecated: leave unset. When set, the mini app must still send this
/// key (`verifyApiKey`) before it is shown. The key ships in the mini
/// app's public JavaScript, so it is not a secret; the bridge's origin
/// check is what restricts access.
@override@JsonKey(name: 'api_key') final  String? apiKey;
@override@JsonKey(name: 'primary_color')@ColorConverter() final  Color primaryColor;
 final  List<String> _requiredPermissions;
@override@JsonKey(name: 'required_permissions') List<String> get requiredPermissions {
  if (_requiredPermissions is EqualUnmodifiableListView) return _requiredPermissions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_requiredPermissions);
}

/// Scopes the mini app may request with `authorize` / `getAccessToken`
/// (needs the `auth` permission). The user still consents to them.
 final  List<String> _authScopes;
/// Scopes the mini app may request with `authorize` / `getAccessToken`
/// (needs the `auth` permission). The user still consents to them.
@override@JsonKey(name: 'auth_scopes') List<String> get authScopes {
  if (_authScopes is EqualUnmodifiableListView) return _authScopes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_authScopes);
}

/// A packaged build of the mini app. The shell installs it and opens it
/// from disk when the phone is offline. An online open uses [url].
@override final  OfflineBundle? offline;

/// Create a copy of MiniAppEntity
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MiniAppEntityCopyWith<_MiniAppEntity> get copyWith => __$MiniAppEntityCopyWithImpl<_MiniAppEntity>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MiniAppEntityToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _MiniAppEntity&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.logoUrl, logoUrl) || other.logoUrl == logoUrl)&&(identical(other.description, description) || other.description == description)&&(identical(other.version, version) || other.version == version)&&(identical(other.requiredVersion, requiredVersion) || other.requiredVersion == requiredVersion)&&(identical(other.url, url) || other.url == url)&&(identical(other.apiKey, apiKey) || other.apiKey == apiKey)&&(identical(other.primaryColor, primaryColor) || other.primaryColor == primaryColor)&&const DeepCollectionEquality().equals(other._requiredPermissions, _requiredPermissions)&&const DeepCollectionEquality().equals(other._authScopes, _authScopes)&&(identical(other.offline, offline) || other.offline == offline));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,logoUrl,description,version,requiredVersion,url,apiKey,primaryColor,const DeepCollectionEquality().hash(_requiredPermissions),const DeepCollectionEquality().hash(_authScopes),offline);

@override
String toString() {
  return 'MiniAppEntity(id: $id, name: $name, logoUrl: $logoUrl, description: $description, version: $version, requiredVersion: $requiredVersion, url: $url, apiKey: $apiKey, primaryColor: $primaryColor, requiredPermissions: $requiredPermissions, authScopes: $authScopes, offline: $offline)';
}


}

/// @nodoc
abstract mixin class _$MiniAppEntityCopyWith<$Res> implements $MiniAppEntityCopyWith<$Res> {
  factory _$MiniAppEntityCopyWith(_MiniAppEntity value, $Res Function(_MiniAppEntity) _then) = __$MiniAppEntityCopyWithImpl;
@override @useResult
$Res call({
 String id, String name,@JsonKey(name: 'logo_url') String? logoUrl, String? description, String version,@JsonKey(name: 'required_version') String requiredVersion, String url,@JsonKey(name: 'api_key') String? apiKey,@JsonKey(name: 'primary_color')@ColorConverter() Color primaryColor,@JsonKey(name: 'required_permissions') List<String> requiredPermissions,@JsonKey(name: 'auth_scopes') List<String> authScopes, OfflineBundle? offline
});


@override $OfflineBundleCopyWith<$Res>? get offline;

}
/// @nodoc
class __$MiniAppEntityCopyWithImpl<$Res>
    implements _$MiniAppEntityCopyWith<$Res> {
  __$MiniAppEntityCopyWithImpl(this._self, this._then);

  final _MiniAppEntity _self;
  final $Res Function(_MiniAppEntity) _then;

/// Create a copy of MiniAppEntity
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? logoUrl = freezed,Object? description = freezed,Object? version = null,Object? requiredVersion = null,Object? url = null,Object? apiKey = freezed,Object? primaryColor = null,Object? requiredPermissions = null,Object? authScopes = null,Object? offline = freezed,}) {
  return _then(_MiniAppEntity(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,logoUrl: freezed == logoUrl ? _self.logoUrl : logoUrl // ignore: cast_nullable_to_non_nullable
as String?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,requiredVersion: null == requiredVersion ? _self.requiredVersion : requiredVersion // ignore: cast_nullable_to_non_nullable
as String,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,apiKey: freezed == apiKey ? _self.apiKey : apiKey // ignore: cast_nullable_to_non_nullable
as String?,primaryColor: null == primaryColor ? _self.primaryColor : primaryColor // ignore: cast_nullable_to_non_nullable
as Color,requiredPermissions: null == requiredPermissions ? _self._requiredPermissions : requiredPermissions // ignore: cast_nullable_to_non_nullable
as List<String>,authScopes: null == authScopes ? _self._authScopes : authScopes // ignore: cast_nullable_to_non_nullable
as List<String>,offline: freezed == offline ? _self.offline : offline // ignore: cast_nullable_to_non_nullable
as OfflineBundle?,
  ));
}

/// Create a copy of MiniAppEntity
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$OfflineBundleCopyWith<$Res>? get offline {
    if (_self.offline == null) {
    return null;
  }

  return $OfflineBundleCopyWith<$Res>(_self.offline!, (value) {
    return _then(_self.copyWith(offline: value));
  });
}
}


/// @nodoc
mixin _$OfflineBundle {

 String get url;/// Identifies the build; a new value makes the shell install it.
 String get version;/// Hex SHA-256 of the zip. The bundle is rejected if it doesn't match.
 String get sha256;
/// Create a copy of OfflineBundle
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$OfflineBundleCopyWith<OfflineBundle> get copyWith => _$OfflineBundleCopyWithImpl<OfflineBundle>(this as OfflineBundle, _$identity);

  /// Serializes this OfflineBundle to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is OfflineBundle&&(identical(other.url, url) || other.url == url)&&(identical(other.version, version) || other.version == version)&&(identical(other.sha256, sha256) || other.sha256 == sha256));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,url,version,sha256);

@override
String toString() {
  return 'OfflineBundle(url: $url, version: $version, sha256: $sha256)';
}


}

/// @nodoc
abstract mixin class $OfflineBundleCopyWith<$Res>  {
  factory $OfflineBundleCopyWith(OfflineBundle value, $Res Function(OfflineBundle) _then) = _$OfflineBundleCopyWithImpl;
@useResult
$Res call({
 String url, String version, String sha256
});




}
/// @nodoc
class _$OfflineBundleCopyWithImpl<$Res>
    implements $OfflineBundleCopyWith<$Res> {
  _$OfflineBundleCopyWithImpl(this._self, this._then);

  final OfflineBundle _self;
  final $Res Function(OfflineBundle) _then;

/// Create a copy of OfflineBundle
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? url = null,Object? version = null,Object? sha256 = null,}) {
  return _then(_self.copyWith(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,sha256: null == sha256 ? _self.sha256 : sha256 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [OfflineBundle].
extension OfflineBundlePatterns on OfflineBundle {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _OfflineBundle value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _OfflineBundle() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _OfflineBundle value)  $default,){
final _that = this;
switch (_that) {
case _OfflineBundle():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _OfflineBundle value)?  $default,){
final _that = this;
switch (_that) {
case _OfflineBundle() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String url,  String version,  String sha256)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _OfflineBundle() when $default != null:
return $default(_that.url,_that.version,_that.sha256);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String url,  String version,  String sha256)  $default,) {final _that = this;
switch (_that) {
case _OfflineBundle():
return $default(_that.url,_that.version,_that.sha256);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String url,  String version,  String sha256)?  $default,) {final _that = this;
switch (_that) {
case _OfflineBundle() when $default != null:
return $default(_that.url,_that.version,_that.sha256);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _OfflineBundle implements OfflineBundle {
  const _OfflineBundle({required this.url, required this.version, required this.sha256});
  factory _OfflineBundle.fromJson(Map<String, dynamic> json) => _$OfflineBundleFromJson(json);

@override final  String url;
/// Identifies the build; a new value makes the shell install it.
@override final  String version;
/// Hex SHA-256 of the zip. The bundle is rejected if it doesn't match.
@override final  String sha256;

/// Create a copy of OfflineBundle
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$OfflineBundleCopyWith<_OfflineBundle> get copyWith => __$OfflineBundleCopyWithImpl<_OfflineBundle>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$OfflineBundleToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _OfflineBundle&&(identical(other.url, url) || other.url == url)&&(identical(other.version, version) || other.version == version)&&(identical(other.sha256, sha256) || other.sha256 == sha256));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,url,version,sha256);

@override
String toString() {
  return 'OfflineBundle(url: $url, version: $version, sha256: $sha256)';
}


}

/// @nodoc
abstract mixin class _$OfflineBundleCopyWith<$Res> implements $OfflineBundleCopyWith<$Res> {
  factory _$OfflineBundleCopyWith(_OfflineBundle value, $Res Function(_OfflineBundle) _then) = __$OfflineBundleCopyWithImpl;
@override @useResult
$Res call({
 String url, String version, String sha256
});




}
/// @nodoc
class __$OfflineBundleCopyWithImpl<$Res>
    implements _$OfflineBundleCopyWith<$Res> {
  __$OfflineBundleCopyWithImpl(this._self, this._then);

  final _OfflineBundle _self;
  final $Res Function(_OfflineBundle) _then;

/// Create a copy of OfflineBundle
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? url = null,Object? version = null,Object? sha256 = null,}) {
  return _then(_OfflineBundle(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,sha256: null == sha256 ? _self.sha256 : sha256 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
