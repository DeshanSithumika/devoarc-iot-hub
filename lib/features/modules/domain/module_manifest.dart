import 'package:freezed_annotation/freezed_annotation.dart';

part 'module_manifest.freezed.dart';
part 'module_manifest.g.dart';

enum ReleaseStatus {
  @JsonValue('DRAFT')
  draft,
  @JsonValue('TESTING')
  testing,
  @JsonValue('RELEASED')
  released,
  @JsonValue('DEPRECATED')
  deprecated,
}

/// How the app talks to a device of this module.
@freezed
abstract class ProtocolSpec with _$ProtocolSpec {
  const factory ProtocolSpec({
    /// ble | wifiAccessPoint | lan | cloud | usb
    required String transport,
    required String name,
    required int version,
    @Default('') String purpose,
  }) = _ProtocolSpec;

  factory ProtocolSpec.fromJson(Map<String, Object?> json) => _$ProtocolSpecFromJson(json);
}

/// Validated module description. It never contains code: it activates a module implemented in the
/// app, or describes a declarative module that the app's module player runs.
@freezed
abstract class ModuleManifest with _$ModuleManifest {
  const ModuleManifest._();

  const factory ModuleManifest({
    required String moduleId,
    required String productId,
    required String name,
    required String category,
    required String tagline,
    required String description,
    required String version,
    required String minimumCoreVersion,
    required List<String> supportedPlatforms,
    required List<String> supportedDeviceModels,
    @Default(<String>[]) List<String> requiredPermissions,
    @Default(<String>[]) List<String> supportedFeatures,
    @Default(<ProtocolSpec>[]) List<ProtocolSpec> communicationProtocols,
    @Default(<String, Object?>{}) Map<String, Object?> configurationSchema,
    @Default(<Map<String, Object?>>[]) List<Map<String, Object?>> commands,
    @Default(<String>[]) List<String> hardwareNotes,

    /// Declarative module definition (`"kind": "declarative"`): how to talk to the device and what
    /// its screens show, as data. Lets a module work without module code in the app; see
    /// lib/device_modules/declarative. Empty for modules implemented in the app.
    @Default(<String, Object?>{}) Map<String, Object?> runtime,

    /// Presentation (optional). The icon is fetched over HTTPS from the catalogue's host and shown
    /// only if its SHA-256 matches [iconSha256], which is covered by the manifest signature.
    @Default('DevoArc') String publisher,
    String? iconUrl,
    String? iconSha256,

    /// Brand accent for this module's cards, e.g. "#1CC6B4".
    String? accentColor,
    required String checksum,
    required ReleaseStatus releaseStatus,
    @Default('') String releaseNotes,
  }) = _ModuleManifest;

  factory ModuleManifest.fromJson(Map<String, Object?> json) => _$ModuleManifestFromJson(json);

  /// RELEASED and DEPRECATED are visible to everyone; TESTING only in non-production builds;
  /// DRAFT never.
  bool visibleIn({required bool production}) => switch (releaseStatus) {
    ReleaseStatus.released || ReleaseStatus.deprecated => true,
    ReleaseStatus.testing => !production,
    ReleaseStatus.draft => false,
  };

  /// DEPRECATED modules stay usable for existing devices but cannot be newly installed.
  bool installableIn({required bool production}) =>
      releaseStatus == ReleaseStatus.released || (releaseStatus == ReleaseStatus.testing && !production);
}

/// Install state shown in the app.
enum ModuleInstallState { available, downloading, installed, updateAvailable, disabled, incompatible, failed }

extension ModuleInstallStateX on ModuleInstallState {
  String get label => switch (this) {
    ModuleInstallState.available => 'Available',
    ModuleInstallState.downloading => 'Installing…',
    ModuleInstallState.installed => 'Installed',
    ModuleInstallState.updateAvailable => 'Update available',
    ModuleInstallState.disabled => 'Disabled',
    ModuleInstallState.incompatible => 'Incompatible',
    ModuleInstallState.failed => 'Failed',
  };
}
