import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/device_link.dart';
import '../../features/devices/domain/registered_device.dart';
import '../../features/modules/domain/device_module.dart';
import 'data/connection_store.dart';
import 'presentation/bodycam_controller.dart';
import 'presentation/screens/bodycam_home_screen.dart';
import 'presentation/screens/pairing_flow_screen.dart';

/// DevoArc BodyCam (ESP32-CAM): QR pairing over the camera's Wi-Fi, local HTTP API with token
/// auth, MJPEG preview, and BLE Wi-Fi provisioning. Ported from DEVOARC-BODYCAM-V1/mobile.
class BodyCamModule extends DeviceModule {
  @override
  String get moduleId => bodyCamModuleId;

  @override
  IconData get icon => Icons.videocam_outlined;

  @override
  Widget buildPairingFlow(BuildContext context) => const BodyCamPairingFlow();

  @override
  Widget buildDeviceHome(BuildContext context, RegisteredDevice device) => BodyCamHomeScreen(device: device);

  /// Last status published by a live controller; never starts polling by itself.
  @override
  Stream<LinkStatus> watchStatus(Ref ref, RegisteredDevice device) => BodyCamStatusHub.instance.watch(device.id);

  @override
  Future<void> deactivate(Ref ref) => NetworkBinder.release();

  @override
  Future<void> onDeviceRemoved(Ref ref, RegisteredDevice device) async {
    ref.invalidate(bodyCamControllerProvider(device.id));
    await NetworkBinder.release();
    await BodyCamConnectionStore.clear(device.id);
  }
}
