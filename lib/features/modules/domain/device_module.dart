import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/device/device_link.dart';
import '../../devices/domain/registered_device.dart';

/// Contract every precompiled product module implements. A downloaded manifest can activate or
/// configure a module that ships in the app, never add new code.
abstract class DeviceModule {
  /// Must equal the `moduleId` in the module's manifest.
  String get moduleId;

  IconData get icon;

  /// Called once per app start for installed, enabled modules, and right after installation.
  /// Start module-wide services here (for example a module that syncs data in the background).
  Future<void> activate(Ref ref) async {}

  /// Called when the module is disabled or uninstalled. Release subscriptions and native resources.
  Future<void> deactivate(Ref ref) async {}

  /// Guided pairing flow. On success it must `Navigator.pop` a [PairedDevice]; on cancel, pop null.
  Widget buildPairingFlow(BuildContext context);

  /// Product dashboard and controls for one registered device.
  Widget buildDeviceHome(BuildContext context, RegisteredDevice device);

  /// Live connection status for the device lists. Modules without a live link return a constant.
  Stream<LinkStatus> watchStatus(Ref ref, RegisteredDevice device) => Stream.value(LinkStatus.disconnected);

  /// Called before the device record and its secrets are deleted: disconnect, forget bonds,
  /// clear module-private state.
  Future<void> onDeviceRemoved(Ref ref, RegisteredDevice device) async {}
}
