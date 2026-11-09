// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'app_config.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AppConfig {

 String get userId; String? get theme; String get apiEndpoint; String? get deviceLocale; double? get topSafeArea;/// Device bottom inset, in logical pixels. The host sends this when the
/// WebView itself is not padded, so a mini app's bottom bar can paint
/// into the home-indicator area and keep its contents above it.
 double get bottomSafeArea;/// Deprecated: use `shell.authorize()` / `shell.getAccessToken()`, which
/// give each mini app its own short-lived, scoped credentials. This is
/// the user's full session token, shared with every mini app.
@Deprecated('Use shell.authorize() or shell.getAccessToken()') String get exchangeToken;/// Whether the device has a network connection. Set by the host; a
/// connection doesn't guarantee a server is reachable.
 bool get isOnline;/// In-app path the host opened this mini app at, such as `/new`.
 String? get launchRoute;
/// Create a copy of AppConfig
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AppConfigCopyWith<AppConfig> get copyWith => _$AppConfigCopyWithImpl<AppConfig>(this as AppConfig, _$identity);

  /// Serializes this AppConfig to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AppConfig&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.theme, theme) || other.theme == theme)&&(identical(other.apiEndpoint, apiEndpoint) || other.apiEndpoint == apiEndpoint)&&(identical(other.deviceLocale, deviceLocale) || other.deviceLocale == deviceLocale)&&(identical(other.topSafeArea, topSafeArea) || other.topSafeArea == topSafeArea)&&(identical(other.bottomSafeArea, bottomSafeArea) || other.bottomSafeArea == bottomSafeArea)&&(identical(other.exchangeToken, exchangeToken) || other.exchangeToken == exchangeToken)&&(identical(other.isOnline, isOnline) || other.isOnline == isOnline)&&(identical(other.launchRoute, launchRoute) || other.launchRoute == launchRoute));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,userId,theme,apiEndpoint,deviceLocale,topSafeArea,bottomSafeArea,exchangeToken,isOnline,launchRoute);

@override
String toString() {
  return 'AppConfig(userId: $userId, theme: $theme, apiEndpoint: $apiEndpoint, deviceLocale: $deviceLocale, topSafeArea: $topSafeArea, bottomSafeArea: $bottomSafeArea, exchangeToken: $exchangeToken, isOnline: $isOnline, launchRoute: $launchRoute)';
}


}

/// @nodoc
abstract mixin class $AppConfigCopyWith<$Res>  {
  factory $AppConfigCopyWith(AppConfig value, $Res Function(AppConfig) _then) = _$AppConfigCopyWithImpl;
@useResult
$Res call({
 String userId, String? theme, String apiEndpoint, String? deviceLocale, double? topSafeArea, double bottomSafeArea,@Deprecated('Use shell.authorize() or shell.getAccessToken()') String exchangeToken, bool isOnline, String? launchRoute
});




}
/// @nodoc
class _$AppConfigCopyWithImpl<$Res>
    implements $AppConfigCopyWith<$Res> {
  _$AppConfigCopyWithImpl(this._self, this._then);

  final AppConfig _self;
  final $Res Function(AppConfig) _then;

/// Create a copy of AppConfig
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,Object? theme = freezed,Object? apiEndpoint = null,Object? deviceLocale = freezed,Object? topSafeArea = freezed,Object? bottomSafeArea = null,Object? exchangeToken = null,Object? isOnline = null,Object? launchRoute = freezed,}) {
  return _then(_self.copyWith(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,theme: freezed == theme ? _self.theme : theme // ignore: cast_nullable_to_non_nullable
as String?,apiEndpoint: null == apiEndpoint ? _self.apiEndpoint : apiEndpoint // ignore: cast_nullable_to_non_nullable
as String,deviceLocale: freezed == deviceLocale ? _self.deviceLocale : deviceLocale // ignore: cast_nullable_to_non_nullable
as String?,topSafeArea: freezed == topSafeArea ? _self.topSafeArea : topSafeArea // ignore: cast_nullable_to_non_nullable
as double?,bottomSafeArea: null == bottomSafeArea ? _self.bottomSafeArea : bottomSafeArea // ignore: cast_nullable_to_non_nullable
as double,exchangeToken: null == exchangeToken ? _self.exchangeToken : exchangeToken // ignore: cast_nullable_to_non_nullable
as String,isOnline: null == isOnline ? _self.isOnline : isOnline // ignore: cast_nullable_to_non_nullable
as bool,launchRoute: freezed == launchRoute ? _self.launchRoute : launchRoute // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [AppConfig].
extension AppConfigPatterns on AppConfig {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AppConfig value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AppConfig() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AppConfig value)  $default,){
final _that = this;
switch (_that) {
case _AppConfig():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AppConfig value)?  $default,){
final _that = this;
switch (_that) {
case _AppConfig() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String userId,  String? theme,  String apiEndpoint,  String? deviceLocale,  double? topSafeArea,  double bottomSafeArea, @Deprecated('Use shell.authorize() or shell.getAccessToken()')  String exchangeToken,  bool isOnline,  String? launchRoute)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AppConfig() when $default != null:
return $default(_that.userId,_that.theme,_that.apiEndpoint,_that.deviceLocale,_that.topSafeArea,_that.bottomSafeArea,_that.exchangeToken,_that.isOnline,_that.launchRoute);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String userId,  String? theme,  String apiEndpoint,  String? deviceLocale,  double? topSafeArea,  double bottomSafeArea, @Deprecated('Use shell.authorize() or shell.getAccessToken()')  String exchangeToken,  bool isOnline,  String? launchRoute)  $default,) {final _that = this;
switch (_that) {
case _AppConfig():
return $default(_that.userId,_that.theme,_that.apiEndpoint,_that.deviceLocale,_that.topSafeArea,_that.bottomSafeArea,_that.exchangeToken,_that.isOnline,_that.launchRoute);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String userId,  String? theme,  String apiEndpoint,  String? deviceLocale,  double? topSafeArea,  double bottomSafeArea, @Deprecated('Use shell.authorize() or shell.getAccessToken()')  String exchangeToken,  bool isOnline,  String? launchRoute)?  $default,) {final _that = this;
switch (_that) {
case _AppConfig() when $default != null:
return $default(_that.userId,_that.theme,_that.apiEndpoint,_that.deviceLocale,_that.topSafeArea,_that.bottomSafeArea,_that.exchangeToken,_that.isOnline,_that.launchRoute);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AppConfig implements AppConfig {
  const _AppConfig({required this.userId, this.theme = "dark", required this.apiEndpoint, this.deviceLocale = "en_US", this.topSafeArea, this.bottomSafeArea = 0, @Deprecated('Use shell.authorize() or shell.getAccessToken()') this.exchangeToken = '', this.isOnline = true, this.launchRoute});
  factory _AppConfig.fromJson(Map<String, dynamic> json) => _$AppConfigFromJson(json);

@override final  String userId;
@override@JsonKey() final  String? theme;
@override final  String apiEndpoint;
@override@JsonKey() final  String? deviceLocale;
@override final  double? topSafeArea;
/// Device bottom inset, in logical pixels. The host sends this when the
/// WebView itself is not padded, so a mini app's bottom bar can paint
/// into the home-indicator area and keep its contents above it.
@override@JsonKey() final  double bottomSafeArea;
/// Deprecated: use `shell.authorize()` / `shell.getAccessToken()`, which
/// give each mini app its own short-lived, scoped credentials. This is
/// the user's full session token, shared with every mini app.
@override@JsonKey()@Deprecated('Use shell.authorize() or shell.getAccessToken()') final  String exchangeToken;
/// Whether the device has a network connection. Set by the host; a
/// connection doesn't guarantee a server is reachable.
@override@JsonKey() final  bool isOnline;
/// In-app path the host opened this mini app at, such as `/new`.
@override final  String? launchRoute;

/// Create a copy of AppConfig
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AppConfigCopyWith<_AppConfig> get copyWith => __$AppConfigCopyWithImpl<_AppConfig>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AppConfigToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _AppConfig&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.theme, theme) || other.theme == theme)&&(identical(other.apiEndpoint, apiEndpoint) || other.apiEndpoint == apiEndpoint)&&(identical(other.deviceLocale, deviceLocale) || other.deviceLocale == deviceLocale)&&(identical(other.topSafeArea, topSafeArea) || other.topSafeArea == topSafeArea)&&(identical(other.bottomSafeArea, bottomSafeArea) || other.bottomSafeArea == bottomSafeArea)&&(identical(other.exchangeToken, exchangeToken) || other.exchangeToken == exchangeToken)&&(identical(other.isOnline, isOnline) || other.isOnline == isOnline)&&(identical(other.launchRoute, launchRoute) || other.launchRoute == launchRoute));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,userId,theme,apiEndpoint,deviceLocale,topSafeArea,bottomSafeArea,exchangeToken,isOnline,launchRoute);

@override
String toString() {
  return 'AppConfig(userId: $userId, theme: $theme, apiEndpoint: $apiEndpoint, deviceLocale: $deviceLocale, topSafeArea: $topSafeArea, bottomSafeArea: $bottomSafeArea, exchangeToken: $exchangeToken, isOnline: $isOnline, launchRoute: $launchRoute)';
}


}

/// @nodoc
abstract mixin class _$AppConfigCopyWith<$Res> implements $AppConfigCopyWith<$Res> {
  factory _$AppConfigCopyWith(_AppConfig value, $Res Function(_AppConfig) _then) = __$AppConfigCopyWithImpl;
@override @useResult
$Res call({
 String userId, String? theme, String apiEndpoint, String? deviceLocale, double? topSafeArea, double bottomSafeArea,@Deprecated('Use shell.authorize() or shell.getAccessToken()') String exchangeToken, bool isOnline, String? launchRoute
});




}
/// @nodoc
class __$AppConfigCopyWithImpl<$Res>
    implements _$AppConfigCopyWith<$Res> {
  __$AppConfigCopyWithImpl(this._self, this._then);

  final _AppConfig _self;
  final $Res Function(_AppConfig) _then;

/// Create a copy of AppConfig
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? userId = null,Object? theme = freezed,Object? apiEndpoint = null,Object? deviceLocale = freezed,Object? topSafeArea = freezed,Object? bottomSafeArea = null,Object? exchangeToken = null,Object? isOnline = null,Object? launchRoute = freezed,}) {
  return _then(_AppConfig(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,theme: freezed == theme ? _self.theme : theme // ignore: cast_nullable_to_non_nullable
as String?,apiEndpoint: null == apiEndpoint ? _self.apiEndpoint : apiEndpoint // ignore: cast_nullable_to_non_nullable
as String,deviceLocale: freezed == deviceLocale ? _self.deviceLocale : deviceLocale // ignore: cast_nullable_to_non_nullable
as String?,topSafeArea: freezed == topSafeArea ? _self.topSafeArea : topSafeArea // ignore: cast_nullable_to_non_nullable
as double?,bottomSafeArea: null == bottomSafeArea ? _self.bottomSafeArea : bottomSafeArea // ignore: cast_nullable_to_non_nullable
as double,exchangeToken: null == exchangeToken ? _self.exchangeToken : exchangeToken // ignore: cast_nullable_to_non_nullable
as String,isOnline: null == isOnline ? _self.isOnline : isOnline // ignore: cast_nullable_to_non_nullable
as bool,launchRoute: freezed == launchRoute ? _self.launchRoute : launchRoute // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
