import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/device_link.dart';
import '../../features/devices/domain/registered_device.dart';
import '../../features/modules/domain/device_module.dart';
import 'data/butterfly_link.dart';
import 'data/butterfly_protocol.dart';
import 'presentation/butterfly_home_screen.dart';
import 'presentation/butterfly_pairing_flow.dart';

/// DevoArc Bionic Butterfly: fly it from the phone over Bluetooth LE (throttle, steer, pitch, arm,
/// glide). Its nRF24 radio remote keeps priority whenever it is switched on.
/// Firmware: DevoArc-Bionic-Butterfly/firmware/butterfly (bf_phone.h holds the shared protocol).
class ButterflyModule extends DeviceModule {
  @override
  String get moduleId => kButterflyModuleId;

  @override
  IconData get icon => Icons.flutter_dash;

  @override
  Widget buildPairingFlow(BuildContext context) => const ButterflyPairingFlow();

  @override
  Widget buildDeviceHome(BuildContext context, RegisteredDevice device) => ButterflyHomeScreen(device: device);

  /// Published by the control screen's live link; never connects by itself.
  @override
  Stream<LinkStatus> watchStatus(Ref ref, RegisteredDevice device) => ButterflyStatusHub.instance.watch(device.id);

  @override
  Future<void> onDeviceRemoved(Ref ref, RegisteredDevice device) async => ButterflyStatusHub.instance.forget(device.id);
}
