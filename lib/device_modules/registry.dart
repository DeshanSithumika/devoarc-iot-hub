import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/modules/domain/device_module.dart';
import 'bodycam/bodycam_module.dart';
import 'orbitdrive/orbitdrive_module.dart';

/// Modules implemented in this app (complex products: encrypted pairing, video, OS integrations).
/// Every other module is declarative: described by its manifest's `runtime` section and run by
/// the module player in device_modules/declarative, so publishing it needs no app update
/// (see ModuleResolver).
///
/// Module code for RC car, drone, robot, robotic arm, RC boat and generic IoT is not registered:
/// no DevoArc hardware or protocol for those products exists in the repository yet
/// (docs/AUDIT_AND_PLAN.md §2).
final moduleImplementationsProvider = Provider<Map<String, DeviceModule>>((ref) {
  final modules = <DeviceModule>[OrbitDriveModule(), BodyCamModule()];
  return {for (final m in modules) m.moduleId: m};
});
