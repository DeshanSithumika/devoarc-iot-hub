import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_link.dart';
import '../../../device_modules/declarative/declarative_module.dart';
import '../../../device_modules/registry.dart';
import '../../modules/data/module_repository.dart';
import '../../modules/domain/device_module.dart';
import '../data/device_repository.dart';

/// The module that runs [moduleId]: built into the app, or a declarative module from its manifest.
final moduleImplProvider = Provider.family<DeviceModule?, String>((ref, moduleId) {
  final builtIn = ref.watch(moduleImplementationsProvider)[moduleId];
  if (builtIn != null) return builtIn;
  final m = ref.watch(moduleEntryProvider(moduleId))?.manifest;
  return m == null ? null : ModuleResolver.resolve(const {}, m).module;
});

/// Live link status of a registered device, as reported by its module.
final deviceLinkStatusProvider = StreamProvider.autoDispose.family<LinkStatus, String>((ref, deviceId) {
  final device = ref.watch(deviceProvider(deviceId)).value;
  if (device == null) return Stream.value(LinkStatus.notConfigured);
  final impl = ref.watch(moduleImplProvider(device.moduleId));
  if (impl == null) return Stream.value(LinkStatus.notConfigured);
  return impl.watchStatus(ref, device);
});
