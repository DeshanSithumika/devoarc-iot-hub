import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/modules/domain/device_module.dart';
import 'bodycam/bodycam_module.dart';
import 'butterfly/butterfly_module.dart';
import 'orbitdrive/orbitdrive_module.dart';

/// Local module registry: maps approved module IDs to the precompiled implementations in this
/// build. A manifest whose moduleId is not here is shown as "needs a newer app".
///
/// Module code for RC car, drone, robot, robotic arm, RC boat and generic IoT is not registered:
/// no DevoArc hardware or protocol for those products exists in the repository yet
/// (docs/AUDIT_AND_PLAN.md §2).
final moduleImplementationsProvider = Provider<Map<String, DeviceModule>>((ref) {
  final modules = <DeviceModule>[OrbitDriveModule(), BodyCamModule(), ButterflyModule()];
  return {for (final m in modules) m.moduleId: m};
});
