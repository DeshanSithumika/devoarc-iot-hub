// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'module_manifest.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ProtocolSpec {

/// ble | wifiAccessPoint | lan | cloud | usb
 String get transport; String get name; int get version; String get purpose;
/// Create a copy of ProtocolSpec
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProtocolSpecCopyWith<ProtocolSpec> get copyWith => _$ProtocolSpecCopyWithImpl<ProtocolSpec>(this as ProtocolSpec, _$identity);

  /// Serializes this ProtocolSpec to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ProtocolSpec;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProtocolSpec&&(identical(other.transport, _this.transport) || other.transport == _this.transport)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.purpose, _this.purpose) || other.purpose == _this.purpose));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ProtocolSpec;
  return Object.hash(runtimeType,_this.transport,_this.name,_this.version,_this.purpose);
}

@override
String toString() {
  final _this = this as ProtocolSpec;
  return 'ProtocolSpec(transport: ${_this.transport}, name: ${_this.name}, version: ${_this.version}, purpose: ${_this.purpose})';
}


}

/// @nodoc
abstract mixin class $ProtocolSpecCopyWith<$Res>  {
  factory $ProtocolSpecCopyWith(ProtocolSpec value, $Res Function(ProtocolSpec) _then) = _$ProtocolSpecCopyWithImpl;
@useResult
$Res call({
 String transport, String name, int version, String purpose
});




}
/// @nodoc
class _$ProtocolSpecCopyWithImpl<$Res>
    implements $ProtocolSpecCopyWith<$Res> {
  _$ProtocolSpecCopyWithImpl(this._self, this._then);

  final ProtocolSpec _self;
  final $Res Function(ProtocolSpec) _then;

/// Create a copy of ProtocolSpec
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? transport = null,Object? name = null,Object? version = null,Object? purpose = null,}) {
  return _then(ProtocolSpec(
transport: null == transport ? _self.transport : transport // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,purpose: null == purpose ? _self.purpose : purpose // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ProtocolSpec].
extension ProtocolSpecPatterns on ProtocolSpec {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProtocolSpec value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProtocolSpec() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProtocolSpec value)  $default,){
final _that = this;
switch (_that) {
case _ProtocolSpec():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProtocolSpec value)?  $default,){
final _that = this;
switch (_that) {
case _ProtocolSpec() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String transport,  String name,  int version,  String purpose)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProtocolSpec() when $default != null:
return $default(_that.transport,_that.name,_that.version,_that.purpose);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String transport,  String name,  int version,  String purpose)  $default,) {final _that = this;
switch (_that) {
case _ProtocolSpec():
return $default(_that.transport,_that.name,_that.version,_that.purpose);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String transport,  String name,  int version,  String purpose)?  $default,) {final _that = this;
switch (_that) {
case _ProtocolSpec() when $default != null:
return $default(_that.transport,_that.name,_that.version,_that.purpose);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ProtocolSpec implements ProtocolSpec {
  const _ProtocolSpec({required this.transport, required this.name, required this.version, this.purpose = ''});
  factory _ProtocolSpec.fromJson(Map<String, dynamic> json) => _$ProtocolSpecFromJson(json);

/// ble | wifiAccessPoint | lan | cloud | usb
@override final  String transport;
@override final  String name;
@override final  int version;
@override@JsonKey() final  String purpose;

/// Create a copy of ProtocolSpec
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProtocolSpecCopyWith<_ProtocolSpec> get copyWith => __$ProtocolSpecCopyWithImpl<_ProtocolSpec>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProtocolSpecToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProtocolSpec&&(identical(other.transport, transport) || other.transport == transport)&&(identical(other.name, name) || other.name == name)&&(identical(other.version, version) || other.version == version)&&(identical(other.purpose, purpose) || other.purpose == purpose));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,transport,name,version,purpose);
}

@override
String toString() {
    return 'ProtocolSpec(transport: $transport, name: $name, version: $version, purpose: $purpose)';
}


}

/// @nodoc
abstract mixin class _$ProtocolSpecCopyWith<$Res> implements $ProtocolSpecCopyWith<$Res> {
  factory _$ProtocolSpecCopyWith(_ProtocolSpec value, $Res Function(_ProtocolSpec) _then) = __$ProtocolSpecCopyWithImpl;
@override @useResult
$Res call({
 String transport, String name, int version, String purpose
});




}
/// @nodoc
class __$ProtocolSpecCopyWithImpl<$Res>
    implements _$ProtocolSpecCopyWith<$Res> {
  __$ProtocolSpecCopyWithImpl(this._self, this._then);

  final _ProtocolSpec _self;
  final $Res Function(_ProtocolSpec) _then;

/// Create a copy of ProtocolSpec
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? transport = null,Object? name = null,Object? version = null,Object? purpose = null,}) {
  return _then(_ProtocolSpec(
transport: null == transport ? _self.transport : transport // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,purpose: null == purpose ? _self.purpose : purpose // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$ModuleManifest {

 String get moduleId; String get productId; String get name; String get category; String get tagline; String get description; String get version; String get minimumCoreVersion; List<String> get supportedPlatforms; List<String> get supportedDeviceModels; List<String> get requiredPermissions; List<String> get supportedFeatures; List<ProtocolSpec> get communicationProtocols; Map<String, Object?> get configurationSchema; List<Map<String, Object?>> get commands; List<String> get hardwareNotes;/// Declarative module definition (`"kind": "declarative"`): how to talk to the device and what
/// its screens show, as data. Lets a module work without module code in the app; see
/// lib/device_modules/declarative. Empty for modules implemented in the app.
 Map<String, Object?> get runtime;/// Presentation (optional). The icon is fetched over HTTPS from the catalogue's host and shown
/// only if its SHA-256 matches [iconSha256], which is covered by the manifest signature.
 String get publisher; String? get iconUrl; String? get iconSha256;/// Brand accent for this module's cards, e.g. "#1CC6B4".
 String? get accentColor; String get checksum; ReleaseStatus get releaseStatus; String get releaseNotes;
/// Create a copy of ModuleManifest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ModuleManifestCopyWith<ModuleManifest> get copyWith => _$ModuleManifestCopyWithImpl<ModuleManifest>(this as ModuleManifest, _$identity);

  /// Serializes this ModuleManifest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ModuleManifest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ModuleManifest&&(identical(other.moduleId, _this.moduleId) || other.moduleId == _this.moduleId)&&(identical(other.productId, _this.productId) || other.productId == _this.productId)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.tagline, _this.tagline) || other.tagline == _this.tagline)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.minimumCoreVersion, _this.minimumCoreVersion) || other.minimumCoreVersion == _this.minimumCoreVersion)&&const DeepCollectionEquality().equals(other.supportedPlatforms, _this.supportedPlatforms)&&const DeepCollectionEquality().equals(other.supportedDeviceModels, _this.supportedDeviceModels)&&const DeepCollectionEquality().equals(other.requiredPermissions, _this.requiredPermissions)&&const DeepCollectionEquality().equals(other.supportedFeatures, _this.supportedFeatures)&&const DeepCollectionEquality().equals(other.communicationProtocols, _this.communicationProtocols)&&const DeepCollectionEquality().equals(other.configurationSchema, _this.configurationSchema)&&const DeepCollectionEquality().equals(other.commands, _this.commands)&&const DeepCollectionEquality().equals(other.hardwareNotes, _this.hardwareNotes)&&const DeepCollectionEquality().equals(other.runtime, _this.runtime)&&(identical(other.publisher, _this.publisher) || other.publisher == _this.publisher)&&(identical(other.iconUrl, _this.iconUrl) || other.iconUrl == _this.iconUrl)&&(identical(other.iconSha256, _this.iconSha256) || other.iconSha256 == _this.iconSha256)&&(identical(other.accentColor, _this.accentColor) || other.accentColor == _this.accentColor)&&(identical(other.checksum, _this.checksum) || other.checksum == _this.checksum)&&(identical(other.releaseStatus, _this.releaseStatus) || other.releaseStatus == _this.releaseStatus)&&(identical(other.releaseNotes, _this.releaseNotes) || other.releaseNotes == _this.releaseNotes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ModuleManifest;
  return Object.hashAll([runtimeType,_this.moduleId,_this.productId,_this.name,_this.category,_this.tagline,_this.description,_this.version,_this.minimumCoreVersion,const DeepCollectionEquality().hash(_this.supportedPlatforms),const DeepCollectionEquality().hash(_this.supportedDeviceModels),const DeepCollectionEquality().hash(_this.requiredPermissions),const DeepCollectionEquality().hash(_this.supportedFeatures),const DeepCollectionEquality().hash(_this.communicationProtocols),const DeepCollectionEquality().hash(_this.configurationSchema),const DeepCollectionEquality().hash(_this.commands),const DeepCollectionEquality().hash(_this.hardwareNotes),const DeepCollectionEquality().hash(_this.runtime),_this.publisher,_this.iconUrl,_this.iconSha256,_this.accentColor,_this.checksum,_this.releaseStatus,_this.releaseNotes]);
}

@override
String toString() {
  final _this = this as ModuleManifest;
  return 'ModuleManifest(moduleId: ${_this.moduleId}, productId: ${_this.productId}, name: ${_this.name}, category: ${_this.category}, tagline: ${_this.tagline}, description: ${_this.description}, version: ${_this.version}, minimumCoreVersion: ${_this.minimumCoreVersion}, supportedPlatforms: ${_this.supportedPlatforms}, supportedDeviceModels: ${_this.supportedDeviceModels}, requiredPermissions: ${_this.requiredPermissions}, supportedFeatures: ${_this.supportedFeatures}, communicationProtocols: ${_this.communicationProtocols}, configurationSchema: ${_this.configurationSchema}, commands: ${_this.commands}, hardwareNotes: ${_this.hardwareNotes}, runtime: ${_this.runtime}, publisher: ${_this.publisher}, iconUrl: ${_this.iconUrl}, iconSha256: ${_this.iconSha256}, accentColor: ${_this.accentColor}, checksum: ${_this.checksum}, releaseStatus: ${_this.releaseStatus}, releaseNotes: ${_this.releaseNotes})';
}


}

/// @nodoc
abstract mixin class $ModuleManifestCopyWith<$Res>  {
  factory $ModuleManifestCopyWith(ModuleManifest value, $Res Function(ModuleManifest) _then) = _$ModuleManifestCopyWithImpl;
@useResult
$Res call({
 String moduleId, String productId, String name, String category, String tagline, String description, String version, String minimumCoreVersion, List<String> supportedPlatforms, List<String> supportedDeviceModels, List<String> requiredPermissions, List<String> supportedFeatures, List<ProtocolSpec> communicationProtocols, Map<String, Object?> configurationSchema, List<Map<String, Object?>> commands, List<String> hardwareNotes, Map<String, Object?> runtime, String publisher, String? iconUrl, String? iconSha256, String? accentColor, String checksum, ReleaseStatus releaseStatus, String releaseNotes
});




}
/// @nodoc
class _$ModuleManifestCopyWithImpl<$Res>
    implements $ModuleManifestCopyWith<$Res> {
  _$ModuleManifestCopyWithImpl(this._self, this._then);

  final ModuleManifest _self;
  final $Res Function(ModuleManifest) _then;

/// Create a copy of ModuleManifest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? moduleId = null,Object? productId = null,Object? name = null,Object? category = null,Object? tagline = null,Object? description = null,Object? version = null,Object? minimumCoreVersion = null,Object? supportedPlatforms = null,Object? supportedDeviceModels = null,Object? requiredPermissions = null,Object? supportedFeatures = null,Object? communicationProtocols = null,Object? configurationSchema = null,Object? commands = null,Object? hardwareNotes = null,Object? runtime = null,Object? publisher = null,Object? iconUrl = freezed,Object? iconSha256 = freezed,Object? accentColor = freezed,Object? checksum = null,Object? releaseStatus = null,Object? releaseNotes = null,}) {
  return _then(ModuleManifest(
moduleId: null == moduleId ? _self.moduleId : moduleId // ignore: cast_nullable_to_non_nullable
as String,productId: null == productId ? _self.productId : productId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,tagline: null == tagline ? _self.tagline : tagline // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,minimumCoreVersion: null == minimumCoreVersion ? _self.minimumCoreVersion : minimumCoreVersion // ignore: cast_nullable_to_non_nullable
as String,supportedPlatforms: null == supportedPlatforms ? _self.supportedPlatforms : supportedPlatforms // ignore: cast_nullable_to_non_nullable
as List<String>,supportedDeviceModels: null == supportedDeviceModels ? _self.supportedDeviceModels : supportedDeviceModels // ignore: cast_nullable_to_non_nullable
as List<String>,requiredPermissions: null == requiredPermissions ? _self.requiredPermissions : requiredPermissions // ignore: cast_nullable_to_non_nullable
as List<String>,supportedFeatures: null == supportedFeatures ? _self.supportedFeatures : supportedFeatures // ignore: cast_nullable_to_non_nullable
as List<String>,communicationProtocols: null == communicationProtocols ? _self.communicationProtocols : communicationProtocols // ignore: cast_nullable_to_non_nullable
as List<ProtocolSpec>,configurationSchema: null == configurationSchema ? _self.configurationSchema : configurationSchema // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>,commands: null == commands ? _self.commands : commands // ignore: cast_nullable_to_non_nullable
as List<Map<String, Object?>>,hardwareNotes: null == hardwareNotes ? _self.hardwareNotes : hardwareNotes // ignore: cast_nullable_to_non_nullable
as List<String>,runtime: null == runtime ? _self.runtime : runtime // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>,publisher: null == publisher ? _self.publisher : publisher // ignore: cast_nullable_to_non_nullable
as String,iconUrl: freezed == iconUrl ? _self.iconUrl : iconUrl // ignore: cast_nullable_to_non_nullable
as String?,iconSha256: freezed == iconSha256 ? _self.iconSha256 : iconSha256 // ignore: cast_nullable_to_non_nullable
as String?,accentColor: freezed == accentColor ? _self.accentColor : accentColor // ignore: cast_nullable_to_non_nullable
as String?,checksum: null == checksum ? _self.checksum : checksum // ignore: cast_nullable_to_non_nullable
as String,releaseStatus: null == releaseStatus ? _self.releaseStatus : releaseStatus // ignore: cast_nullable_to_non_nullable
as ReleaseStatus,releaseNotes: null == releaseNotes ? _self.releaseNotes : releaseNotes // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ModuleManifest].
extension ModuleManifestPatterns on ModuleManifest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ModuleManifest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ModuleManifest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ModuleManifest value)  $default,){
final _that = this;
switch (_that) {
case _ModuleManifest():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ModuleManifest value)?  $default,){
final _that = this;
switch (_that) {
case _ModuleManifest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String moduleId,  String productId,  String name,  String category,  String tagline,  String description,  String version,  String minimumCoreVersion,  List<String> supportedPlatforms,  List<String> supportedDeviceModels,  List<String> requiredPermissions,  List<String> supportedFeatures,  List<ProtocolSpec> communicationProtocols,  Map<String, Object?> configurationSchema,  List<Map<String, Object?>> commands,  List<String> hardwareNotes,  Map<String, Object?> runtime,  String publisher,  String? iconUrl,  String? iconSha256,  String? accentColor,  String checksum,  ReleaseStatus releaseStatus,  String releaseNotes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ModuleManifest() when $default != null:
return $default(_that.moduleId,_that.productId,_that.name,_that.category,_that.tagline,_that.description,_that.version,_that.minimumCoreVersion,_that.supportedPlatforms,_that.supportedDeviceModels,_that.requiredPermissions,_that.supportedFeatures,_that.communicationProtocols,_that.configurationSchema,_that.commands,_that.hardwareNotes,_that.runtime,_that.publisher,_that.iconUrl,_that.iconSha256,_that.accentColor,_that.checksum,_that.releaseStatus,_that.releaseNotes);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String moduleId,  String productId,  String name,  String category,  String tagline,  String description,  String version,  String minimumCoreVersion,  List<String> supportedPlatforms,  List<String> supportedDeviceModels,  List<String> requiredPermissions,  List<String> supportedFeatures,  List<ProtocolSpec> communicationProtocols,  Map<String, Object?> configurationSchema,  List<Map<String, Object?>> commands,  List<String> hardwareNotes,  Map<String, Object?> runtime,  String publisher,  String? iconUrl,  String? iconSha256,  String? accentColor,  String checksum,  ReleaseStatus releaseStatus,  String releaseNotes)  $default,) {final _that = this;
switch (_that) {
case _ModuleManifest():
return $default(_that.moduleId,_that.productId,_that.name,_that.category,_that.tagline,_that.description,_that.version,_that.minimumCoreVersion,_that.supportedPlatforms,_that.supportedDeviceModels,_that.requiredPermissions,_that.supportedFeatures,_that.communicationProtocols,_that.configurationSchema,_that.commands,_that.hardwareNotes,_that.runtime,_that.publisher,_that.iconUrl,_that.iconSha256,_that.accentColor,_that.checksum,_that.releaseStatus,_that.releaseNotes);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String moduleId,  String productId,  String name,  String category,  String tagline,  String description,  String version,  String minimumCoreVersion,  List<String> supportedPlatforms,  List<String> supportedDeviceModels,  List<String> requiredPermissions,  List<String> supportedFeatures,  List<ProtocolSpec> communicationProtocols,  Map<String, Object?> configurationSchema,  List<Map<String, Object?>> commands,  List<String> hardwareNotes,  Map<String, Object?> runtime,  String publisher,  String? iconUrl,  String? iconSha256,  String? accentColor,  String checksum,  ReleaseStatus releaseStatus,  String releaseNotes)?  $default,) {final _that = this;
switch (_that) {
case _ModuleManifest() when $default != null:
return $default(_that.moduleId,_that.productId,_that.name,_that.category,_that.tagline,_that.description,_that.version,_that.minimumCoreVersion,_that.supportedPlatforms,_that.supportedDeviceModels,_that.requiredPermissions,_that.supportedFeatures,_that.communicationProtocols,_that.configurationSchema,_that.commands,_that.hardwareNotes,_that.runtime,_that.publisher,_that.iconUrl,_that.iconSha256,_that.accentColor,_that.checksum,_that.releaseStatus,_that.releaseNotes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ModuleManifest extends ModuleManifest {
  const _ModuleManifest({required this.moduleId, required this.productId, required this.name, required this.category, required this.tagline, required this.description, required this.version, required this.minimumCoreVersion, required  List<String> supportedPlatforms, required  List<String> supportedDeviceModels,  List<String> requiredPermissions = const <String>[],  List<String> supportedFeatures = const <String>[],  List<ProtocolSpec> communicationProtocols = const <ProtocolSpec>[],  Map<String, Object?> configurationSchema = const <String, Object?>{},  List<Map<String, Object?>> commands = const <Map<String, Object?>>[],  List<String> hardwareNotes = const <String>[],  Map<String, Object?> runtime = const <String, Object?>{}, this.publisher = 'DevoArc', this.iconUrl, this.iconSha256, this.accentColor, required this.checksum, required this.releaseStatus, this.releaseNotes = ''}): _supportedPlatforms = supportedPlatforms,_supportedDeviceModels = supportedDeviceModels,_requiredPermissions = requiredPermissions,_supportedFeatures = supportedFeatures,_communicationProtocols = communicationProtocols,_configurationSchema = configurationSchema,_commands = commands,_hardwareNotes = hardwareNotes,_runtime = runtime,super._();
  factory _ModuleManifest.fromJson(Map<String, dynamic> json) => _$ModuleManifestFromJson(json);

@override final  String moduleId;
@override final  String productId;
@override final  String name;
@override final  String category;
@override final  String tagline;
@override final  String description;
@override final  String version;
@override final  String minimumCoreVersion;
 final  List<String> _supportedPlatforms;
@override List<String> get supportedPlatforms {
  if (_supportedPlatforms is EqualUnmodifiableListView) return _supportedPlatforms;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_supportedPlatforms);
}

 final  List<String> _supportedDeviceModels;
@override List<String> get supportedDeviceModels {
  if (_supportedDeviceModels is EqualUnmodifiableListView) return _supportedDeviceModels;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_supportedDeviceModels);
}

 final  List<String> _requiredPermissions;
@override@JsonKey() List<String> get requiredPermissions {
  if (_requiredPermissions is EqualUnmodifiableListView) return _requiredPermissions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_requiredPermissions);
}

 final  List<String> _supportedFeatures;
@override@JsonKey() List<String> get supportedFeatures {
  if (_supportedFeatures is EqualUnmodifiableListView) return _supportedFeatures;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_supportedFeatures);
}

 final  List<ProtocolSpec> _communicationProtocols;
@override@JsonKey() List<ProtocolSpec> get communicationProtocols {
  if (_communicationProtocols is EqualUnmodifiableListView) return _communicationProtocols;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_communicationProtocols);
}

 final  Map<String, Object?> _configurationSchema;
@override@JsonKey() Map<String, Object?> get configurationSchema {
  if (_configurationSchema is EqualUnmodifiableMapView) return _configurationSchema;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_configurationSchema);
}

 final  List<Map<String, Object?>> _commands;
@override@JsonKey() List<Map<String, Object?>> get commands {
  if (_commands is EqualUnmodifiableListView) return _commands;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_commands);
}

 final  List<String> _hardwareNotes;
@override@JsonKey() List<String> get hardwareNotes {
  if (_hardwareNotes is EqualUnmodifiableListView) return _hardwareNotes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_hardwareNotes);
}

/// Declarative module definition (`"kind": "declarative"`): how to talk to the device and what
/// its screens show, as data. Lets a module work without module code in the app; see
/// lib/device_modules/declarative. Empty for modules implemented in the app.
 final  Map<String, Object?> _runtime;
/// Declarative module definition (`"kind": "declarative"`): how to talk to the device and what
/// its screens show, as data. Lets a module work without module code in the app; see
/// lib/device_modules/declarative. Empty for modules implemented in the app.
@override@JsonKey() Map<String, Object?> get runtime {
  if (_runtime is EqualUnmodifiableMapView) return _runtime;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_runtime);
}

/// Presentation (optional). The icon is fetched over HTTPS from the catalogue's host and shown
/// only if its SHA-256 matches [iconSha256], which is covered by the manifest signature.
@override@JsonKey() final  String publisher;
@override final  String? iconUrl;
@override final  String? iconSha256;
/// Brand accent for this module's cards, e.g. "#1CC6B4".
@override final  String? accentColor;
@override final  String checksum;
@override final  ReleaseStatus releaseStatus;
@override@JsonKey() final  String releaseNotes;

/// Create a copy of ModuleManifest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ModuleManifestCopyWith<_ModuleManifest> get copyWith => __$ModuleManifestCopyWithImpl<_ModuleManifest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ModuleManifestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ModuleManifest&&(identical(other.moduleId, moduleId) || other.moduleId == moduleId)&&(identical(other.productId, productId) || other.productId == productId)&&(identical(other.name, name) || other.name == name)&&(identical(other.category, category) || other.category == category)&&(identical(other.tagline, tagline) || other.tagline == tagline)&&(identical(other.description, description) || other.description == description)&&(identical(other.version, version) || other.version == version)&&(identical(other.minimumCoreVersion, minimumCoreVersion) || other.minimumCoreVersion == minimumCoreVersion)&&const DeepCollectionEquality().equals(other.supportedPlatforms, _supportedPlatforms)&&const DeepCollectionEquality().equals(other.supportedDeviceModels, _supportedDeviceModels)&&const DeepCollectionEquality().equals(other.requiredPermissions, _requiredPermissions)&&const DeepCollectionEquality().equals(other.supportedFeatures, _supportedFeatures)&&const DeepCollectionEquality().equals(other.communicationProtocols, _communicationProtocols)&&const DeepCollectionEquality().equals(other.configurationSchema, _configurationSchema)&&const DeepCollectionEquality().equals(other.commands, _commands)&&const DeepCollectionEquality().equals(other.hardwareNotes, _hardwareNotes)&&const DeepCollectionEquality().equals(other.runtime, _runtime)&&(identical(other.publisher, publisher) || other.publisher == publisher)&&(identical(other.iconUrl, iconUrl) || other.iconUrl == iconUrl)&&(identical(other.iconSha256, iconSha256) || other.iconSha256 == iconSha256)&&(identical(other.accentColor, accentColor) || other.accentColor == accentColor)&&(identical(other.checksum, checksum) || other.checksum == checksum)&&(identical(other.releaseStatus, releaseStatus) || other.releaseStatus == releaseStatus)&&(identical(other.releaseNotes, releaseNotes) || other.releaseNotes == releaseNotes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,moduleId,productId,name,category,tagline,description,version,minimumCoreVersion,const DeepCollectionEquality().hash(_supportedPlatforms),const DeepCollectionEquality().hash(_supportedDeviceModels),const DeepCollectionEquality().hash(_requiredPermissions),const DeepCollectionEquality().hash(_supportedFeatures),const DeepCollectionEquality().hash(_communicationProtocols),const DeepCollectionEquality().hash(_configurationSchema),const DeepCollectionEquality().hash(_commands),const DeepCollectionEquality().hash(_hardwareNotes),const DeepCollectionEquality().hash(_runtime),publisher,iconUrl,iconSha256,accentColor,checksum,releaseStatus,releaseNotes]);
}

@override
String toString() {
    return 'ModuleManifest(moduleId: $moduleId, productId: $productId, name: $name, category: $category, tagline: $tagline, description: $description, version: $version, minimumCoreVersion: $minimumCoreVersion, supportedPlatforms: $supportedPlatforms, supportedDeviceModels: $supportedDeviceModels, requiredPermissions: $requiredPermissions, supportedFeatures: $supportedFeatures, communicationProtocols: $communicationProtocols, configurationSchema: $configurationSchema, commands: $commands, hardwareNotes: $hardwareNotes, runtime: $runtime, publisher: $publisher, iconUrl: $iconUrl, iconSha256: $iconSha256, accentColor: $accentColor, checksum: $checksum, releaseStatus: $releaseStatus, releaseNotes: $releaseNotes)';
}


}

/// @nodoc
abstract mixin class _$ModuleManifestCopyWith<$Res> implements $ModuleManifestCopyWith<$Res> {
  factory _$ModuleManifestCopyWith(_ModuleManifest value, $Res Function(_ModuleManifest) _then) = __$ModuleManifestCopyWithImpl;
@override @useResult
$Res call({
 String moduleId, String productId, String name, String category, String tagline, String description, String version, String minimumCoreVersion, List<String> supportedPlatforms, List<String> supportedDeviceModels, List<String> requiredPermissions, List<String> supportedFeatures, List<ProtocolSpec> communicationProtocols, Map<String, Object?> configurationSchema, List<Map<String, Object?>> commands, List<String> hardwareNotes, Map<String, Object?> runtime, String publisher, String? iconUrl, String? iconSha256, String? accentColor, String checksum, ReleaseStatus releaseStatus, String releaseNotes
});




}
/// @nodoc
class __$ModuleManifestCopyWithImpl<$Res>
    implements _$ModuleManifestCopyWith<$Res> {
  __$ModuleManifestCopyWithImpl(this._self, this._then);

  final _ModuleManifest _self;
  final $Res Function(_ModuleManifest) _then;

/// Create a copy of ModuleManifest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? moduleId = null,Object? productId = null,Object? name = null,Object? category = null,Object? tagline = null,Object? description = null,Object? version = null,Object? minimumCoreVersion = null,Object? supportedPlatforms = null,Object? supportedDeviceModels = null,Object? requiredPermissions = null,Object? supportedFeatures = null,Object? communicationProtocols = null,Object? configurationSchema = null,Object? commands = null,Object? hardwareNotes = null,Object? runtime = null,Object? publisher = null,Object? iconUrl = freezed,Object? iconSha256 = freezed,Object? accentColor = freezed,Object? checksum = null,Object? releaseStatus = null,Object? releaseNotes = null,}) {
  return _then(_ModuleManifest(
moduleId: null == moduleId ? _self.moduleId : moduleId // ignore: cast_nullable_to_non_nullable
as String,productId: null == productId ? _self.productId : productId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,tagline: null == tagline ? _self.tagline : tagline // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,minimumCoreVersion: null == minimumCoreVersion ? _self.minimumCoreVersion : minimumCoreVersion // ignore: cast_nullable_to_non_nullable
as String,supportedPlatforms: null == supportedPlatforms ? _self._supportedPlatforms : supportedPlatforms // ignore: cast_nullable_to_non_nullable
as List<String>,supportedDeviceModels: null == supportedDeviceModels ? _self._supportedDeviceModels : supportedDeviceModels // ignore: cast_nullable_to_non_nullable
as List<String>,requiredPermissions: null == requiredPermissions ? _self._requiredPermissions : requiredPermissions // ignore: cast_nullable_to_non_nullable
as List<String>,supportedFeatures: null == supportedFeatures ? _self._supportedFeatures : supportedFeatures // ignore: cast_nullable_to_non_nullable
as List<String>,communicationProtocols: null == communicationProtocols ? _self._communicationProtocols : communicationProtocols // ignore: cast_nullable_to_non_nullable
as List<ProtocolSpec>,configurationSchema: null == configurationSchema ? _self._configurationSchema : configurationSchema // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>,commands: null == commands ? _self._commands : commands // ignore: cast_nullable_to_non_nullable
as List<Map<String, Object?>>,hardwareNotes: null == hardwareNotes ? _self._hardwareNotes : hardwareNotes // ignore: cast_nullable_to_non_nullable
as List<String>,runtime: null == runtime ? _self._runtime : runtime // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>,publisher: null == publisher ? _self.publisher : publisher // ignore: cast_nullable_to_non_nullable
as String,iconUrl: freezed == iconUrl ? _self.iconUrl : iconUrl // ignore: cast_nullable_to_non_nullable
as String?,iconSha256: freezed == iconSha256 ? _self.iconSha256 : iconSha256 // ignore: cast_nullable_to_non_nullable
as String?,accentColor: freezed == accentColor ? _self.accentColor : accentColor // ignore: cast_nullable_to_non_nullable
as String?,checksum: null == checksum ? _self.checksum : checksum // ignore: cast_nullable_to_non_nullable
as String,releaseStatus: null == releaseStatus ? _self.releaseStatus : releaseStatus // ignore: cast_nullable_to_non_nullable
as ReleaseStatus,releaseNotes: null == releaseNotes ? _self.releaseNotes : releaseNotes // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
