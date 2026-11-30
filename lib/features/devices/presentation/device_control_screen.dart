import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/da_widgets.dart';
import '../../modules/data/module_repository.dart';
import '../data/device_repository.dart';
import 'device_providers.dart';

/// Hosts a module's device home. Core owns the route; the module owns everything inside it.
class DeviceControlScreen extends ConsumerWidget {
  const DeviceControlScreen({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final device = ref.watch(deviceProvider(deviceId));
    return device.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(message: '$e'),
      ),
      data: (d) {
        if (d == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(icon: Icons.link_off, title: 'Device not found', message: ''),
          );
        }
        final impl = ref.watch(moduleImplProvider(d.moduleId));
        final active = ref.watch(moduleEntryProvider(d.moduleId))?.isActive ?? false;
        if (impl == null || !active) {
          return Scaffold(
            appBar: AppBar(title: Text(d.name)),
            body: const EmptyState(
              icon: Icons.extension_off_outlined,
              title: 'Module not active',
              message: 'Install or enable this device\'s module in Explore.',
            ),
          );
        }
        return impl.buildDeviceHome(context, d);
      },
    );
  }
}
