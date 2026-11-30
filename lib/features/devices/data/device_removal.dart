import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/log.dart';
import '../../../device_modules/registry.dart';
import '../../notifications/data/event_log.dart';
import '../domain/registered_device.dart';
import 'device_repository.dart';

/// Removes a device: lets its module disconnect and clean up, then deletes the record and every
/// secret stored for it. Removal succeeds even when the hardware is unreachable.
class DeviceRemoval {
  DeviceRemoval(this._ref);
  final Ref _ref;

  Future<void> remove(RegisteredDevice device) async {
    final impl = _ref.read(moduleImplementationsProvider)[device.moduleId];
    try {
      await impl?.onDeviceRemoved(_ref, device);
    } catch (e) {
      Log.e('devices', 'module cleanup for ${device.id} failed', e);
    }
    await _ref.read(deviceRepositoryProvider).remove(device.id);
    await _ref.read(eventLogProvider).add(EventKind.deviceRemoved, '${device.name} removed');
  }
}

final deviceRemovalProvider = Provider<DeviceRemoval>(DeviceRemoval.new);
