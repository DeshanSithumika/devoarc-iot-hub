import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/device_link.dart';
import '../../features/devices/domain/registered_device.dart';
import '../../features/modules/domain/device_module.dart';
import 'orbit_providers.dart';
import 'presentation/orbit_device_home.dart';
import 'presentation/pairing_flow.dart';

/// DevoArc OrbitDrive: round dashboard display fed by the phone over encrypted BLE, with optional
/// Wi-Fi stand-alone mode and authenticated LAN remote control. Ported from the stand-alone app
/// (DEVOARC-ORBITDRIVE-V1/mobile/orbitdrive_flutter).
class OrbitDriveModule extends DeviceModule {
  @override
  String get moduleId => kOrbitModuleId;

  @override
  IconData get icon => Icons.trip_origin;

  /// Starts GPS/weather/media/notification sync and reconnects to the registered OrbitDrive.
  @override
  Future<void> activate(Ref ref) => ref.read(orbitServicesProvider).start();

  /// Stops every service, disconnects and releases native listeners.
  @override
  Future<void> deactivate(Ref ref) => ref.read(orbitServicesProvider).stop();

  @override
  Widget buildPairingFlow(BuildContext context) => const OrbitPairingFlow();

  @override
  Widget buildDeviceHome(BuildContext context, RegisteredDevice device) => OrbitDeviceHome(device: device);

  @override
  Stream<LinkStatus> watchStatus(Ref ref, RegisteredDevice device) => orbitStatusStream(ref.read(orbitServicesProvider), device);

  @override
  Future<void> onDeviceRemoved(Ref ref, RegisteredDevice device) async {
    final s = ref.read(orbitServicesProvider);
    await s.forgetDevice(device);
    if (s.started) await s.connectRegistered(excludeId: device.id); // the record is deleted after this returns
  }
}
