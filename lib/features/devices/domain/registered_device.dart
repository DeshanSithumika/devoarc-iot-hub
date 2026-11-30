import '../../../core/device/device_link.dart';

enum Ownership {
  /// Registered on this phone only (local mode, no DevoArc account).
  local,

  /// Sent to the backend, verification not yet confirmed.
  pending,

  /// The backend confirmed this customer owns the device.
  verified,
}

class RegisteredDevice {
  const RegisteredDevice({
    required this.id,
    required this.moduleId,
    required this.name,
    required this.model,
    required this.hardwareId,
    required this.transport,
    required this.ownership,
    required this.createdAt,
    this.firmwareVersion,
    this.lastConnectedAt,
    this.batteryPct,
  });

  final String id;
  final String moduleId;
  final String name;
  final String model;
  final String hardwareId;
  final DeviceTransport transport;
  final Ownership ownership;
  final DateTime createdAt;
  final String? firmwareVersion;
  final DateTime? lastConnectedAt;
  final int? batteryPct;
}

/// What a module's pairing flow hands back when the hardware was paired successfully.
class PairedDevice {
  const PairedDevice({
    required this.moduleId,
    required this.name,
    required this.model,
    required this.hardwareId,
    required this.transport,
    this.firmwareVersion,
    this.secrets = const {},
  });

  final String moduleId;
  final String name;
  final String model;
  final String hardwareId;
  final DeviceTransport transport;
  final String? firmwareVersion;

  /// Per-device secrets (API token, Wi-Fi password…) to put in secure storage.
  final Map<String, String> secrets;
}
