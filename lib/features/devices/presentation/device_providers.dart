import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_link.dart';
import '../../../device_modules/registry.dart';
import '../../modules/domain/device_module.dart';
import '../data/device_repository.dart';

final moduleImplProvider = Provider.family<DeviceModule?, String>((ref, moduleId) => ref.watch(moduleImplementationsProvider)[moduleId]);

/// Live link status of a registered device, as reported by its module.
final deviceLinkStatusProvider = StreamProvider.autoDispose.family<LinkStatus, String>((ref, deviceId) {
  final device = ref.watch(deviceProvider(deviceId)).value;
  if (device == null) return Stream.value(LinkStatus.notConfigured);
  final impl = ref.watch(moduleImplProvider(device.moduleId));
  if (impl == null) return Stream.value(LinkStatus.notConfigured);
  return impl.watchStatus(ref, device);
});
