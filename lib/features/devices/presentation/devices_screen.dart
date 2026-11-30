import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../data/device_repository.dart';
import '../domain/registered_device.dart';
import 'device_providers.dart';
import 'device_tile.dart';

class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(devicesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My devices')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/devices/add'),
        icon: const Icon(Icons.add),
        label: const Text('Add device'),
      ),
      body: devices.when(
        loading: () => const SkeletonList(count: 3),
        error: (e, _) => ErrorState(message: '$e', onRetry: () => ref.invalidate(devicesProvider)),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.devices_other,
              title: 'No devices yet',
              message: 'Pair your first DevoArc device. You will need its module installed — the pairing flow will help you.',
              action: FilledButton.icon(
                onPressed: () => context.push('/devices/add'),
                icon: const Icon(Icons.add),
                label: const Text('Add device'),
              ),
              secondaryAction: TextButton(onPressed: () => context.go('/explore'), child: const Text('Browse modules')),
            );
          }
          // "Online" = the module reports a usable or establishing link right now.
          bool isOnline(RegisteredDevice d) => switch (ref.watch(deviceLinkStatusProvider(d.id)).value) {
            LinkStatus.connected || LinkStatus.connecting || LinkStatus.pairing || LinkStatus.reconnecting => true,
            _ => false,
          };
          final online = list.where(isOnline).toList();
          final offline = list.where((d) => !online.contains(d)).toList();
          final pad = contentInsets(context);
          Widget group(String title, List<RegisteredDevice> items, int base) => SliverMainAxisGroup(
            slivers: [
              SliverPadding(
                padding: pad,
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    '$title · ${items.length}',
                    padding: const EdgeInsets.only(top: DaSpace.lg, bottom: DaSpace.sm),
                  ),
                ),
              ),
              SliverPadding(
                padding: pad,
                sliver: SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: DaSpace.sm),
                  itemBuilder: (_, i) => FadeSlideIn(index: base + i, child: DeviceTile(items[i])),
                ),
              ),
            ],
          );
          return CustomScrollView(
            slivers: [
              if (online.isNotEmpty) group('Online', online, 0),
              if (offline.isNotEmpty) group('Offline', offline, online.length),
              const SliverToBoxAdapter(child: SizedBox(height: 112)),
            ],
          );
        },
      ),
    );
  }
}
