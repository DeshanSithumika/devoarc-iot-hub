/// Hardware-independent communication contracts. Product modules implement these on top of a
/// transport adapter (BLE, Wi-Fi/LAN HTTP, cloud). Nothing here imports Flutter UI.
library;

import 'dart:async';

enum DeviceTransport { ble, wifiAccessPoint, lan, cloud, usb }

/// Connection lifecycle shared by every module so Core screens can show one consistent status.
enum LinkStatus { notConfigured, disconnected, connecting, pairing, connected, reconnecting, unauthorized, failed }

extension LinkStatusX on LinkStatus {
  bool get isUsable => this == LinkStatus.connected;
  String get label => switch (this) {
    LinkStatus.notConfigured => 'Not set up',
    LinkStatus.disconnected => 'Offline',
    LinkStatus.connecting => 'Connecting…',
    LinkStatus.pairing => 'Pairing…',
    LinkStatus.connected => 'Connected',
    LinkStatus.reconnecting => 'Reconnecting…',
    LinkStatus.unauthorized => 'Not authorised',
    LinkStatus.failed => 'Connection failed',
  };
}

/// What a connected device reports about itself. Every field is optional: devices only report
/// what their hardware supports, and the UI shows only what is present.
class DeviceSnapshot {
  const DeviceSnapshot({
    required this.status,
    this.firmwareVersion,
    this.protocolVersion,
    this.batteryPct,
    this.batteryVolts,
    this.rssi,
    this.temperatureC,
    this.uptime,
    this.updatedAt,
  });

  final LinkStatus status;
  final String? firmwareVersion;
  final int? protocolVersion;
  final int? batteryPct;
  final double? batteryVolts;
  final int? rssi;
  final double? temperatureC;
  final Duration? uptime;
  final DateTime? updatedAt;

  /// Data older than [maxAge] is shown as stale rather than live.
  bool isStale(Duration maxAge, {DateTime? now}) => updatedAt == null || (now ?? DateTime.now()).difference(updatedAt!) > maxAge;
}

abstract interface class DeviceConnectionProvider {
  Stream<LinkStatus> get statusStream;
  LinkStatus get status;
  Future<void> connect();
  Future<void> disconnect();
}

abstract interface class DeviceTelemetryProvider {
  Stream<DeviceSnapshot> get snapshots;
}

/// Result of a command. `accepted` only when the device acknowledged it: a command must never
/// appear successful when no valid connection exists.
class CommandResult {
  const CommandResult.accepted() : accepted = true, error = null;
  const CommandResult.rejected(this.error) : accepted = false;
  final bool accepted;
  final String? error;
}

abstract interface class DeviceCommandProvider {
  Future<CommandResult> send(String command, {Map<String, Object?> args = const {}});
}

/// Raised when a transport operation cannot complete; carries a user-facing message.
class DeviceLinkException implements Exception {
  DeviceLinkException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Runs [op] with a timeout, mapping timeouts to a [DeviceLinkException].
Future<T> withDeviceTimeout<T>(Future<T> op, Duration timeout, String what) =>
    op.timeout(timeout, onTimeout: () => throw DeviceLinkException('$what timed out'));
