// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'module_manifest.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ProtocolSpec _$ProtocolSpecFromJson(Map<String, dynamic> json) =>
    _ProtocolSpec(
      transport: json['transport'] as String,
      name: json['name'] as String,
      version: (json['version'] as num).toInt(),
      purpose: json['purpose'] as String? ?? '',
    );

Map<String, dynamic> _$ProtocolSpecToJson(_ProtocolSpec instance) =>
    <String, dynamic>{
      'transport': instance.transport,
      'name': instance.name,
      'version': instance.version,
      'purpose': instance.purpose,
    };

_ModuleManifest _$ModuleManifestFromJson(Map<String, dynamic> json) =>
    _ModuleManifest(
      moduleId: json['moduleId'] as String,
      productId: json['productId'] as String,
      name: json['name'] as String,
      category: json['category'] as String,
      tagline: json['tagline'] as String,
      description: json['description'] as String,
      version: json['version'] as String,
      minimumCoreVersion: json['minimumCoreVersion'] as String,
      supportedPlatforms: (json['supportedPlatforms'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      supportedDeviceModels: (json['supportedDeviceModels'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      requiredPermissions:
          (json['requiredPermissions'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      supportedFeatures:
          (json['supportedFeatures'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      communicationProtocols:
          (json['communicationProtocols'] as List<dynamic>?)
              ?.map((e) => ProtocolSpec.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <ProtocolSpec>[],
      configurationSchema:
          json['configurationSchema'] as Map<String, dynamic>? ??
          const <String, Object?>{},
      commands:
          (json['commands'] as List<dynamic>?)
              ?.map((e) => e as Map<String, dynamic>)
              .toList() ??
          const <Map<String, Object?>>[],
      hardwareNotes:
          (json['hardwareNotes'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      runtime:
          json['runtime'] as Map<String, dynamic>? ?? const <String, Object?>{},
      publisher: json['publisher'] as String? ?? 'DevoArc',
      iconUrl: json['iconUrl'] as String?,
      iconSha256: json['iconSha256'] as String?,
      accentColor: json['accentColor'] as String?,
      checksum: json['checksum'] as String,
      releaseStatus: $enumDecode(_$ReleaseStatusEnumMap, json['releaseStatus']),
      releaseNotes: json['releaseNotes'] as String? ?? '',
    );

Map<String, dynamic> _$ModuleManifestToJson(_ModuleManifest instance) =>
    <String, dynamic>{
      'moduleId': instance.moduleId,
      'productId': instance.productId,
      'name': instance.name,
      'category': instance.category,
      'tagline': instance.tagline,
      'description': instance.description,
      'version': instance.version,
      'minimumCoreVersion': instance.minimumCoreVersion,
      'supportedPlatforms': instance.supportedPlatforms,
      'supportedDeviceModels': instance.supportedDeviceModels,
      'requiredPermissions': instance.requiredPermissions,
      'supportedFeatures': instance.supportedFeatures,
      'communicationProtocols': instance.communicationProtocols,
      'configurationSchema': instance.configurationSchema,
      'commands': instance.commands,
      'hardwareNotes': instance.hardwareNotes,
      'runtime': instance.runtime,
      'publisher': instance.publisher,
      'iconUrl': instance.iconUrl,
      'iconSha256': instance.iconSha256,
      'accentColor': instance.accentColor,
      'checksum': instance.checksum,
      'releaseStatus': _$ReleaseStatusEnumMap[instance.releaseStatus]!,
      'releaseNotes': instance.releaseNotes,
    };

const _$ReleaseStatusEnumMap = {
  ReleaseStatus.draft: 'DRAFT',
  ReleaseStatus.testing: 'TESTING',
  ReleaseStatus.released: 'RELEASED',
  ReleaseStatus.deprecated: 'DEPRECATED',
};
