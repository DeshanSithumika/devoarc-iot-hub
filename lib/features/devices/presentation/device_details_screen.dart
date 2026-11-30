import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../core/widgets/module_icon.dart';
import '../../../core/widgets/orbit_backdrop.dart';
import '../../modules/data/module_repository.dart';
import '../data/device_removal.dart';
import '../data/device_repository.dart';
import '../domain/registered_device.dart';
import 'device_providers.dart';

class DeviceDetailsScreen extends ConsumerWidget {
  const DeviceDetailsScreen({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(deviceProvider(deviceId));
    return async.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(message: '$e'),
      ),
      data: (device) {
        if (device == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(icon: Icons.link_off, title: 'Device not found', message: 'It may have been removed.'),
          );
        }
        return _Details(device: device);
      },
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details({required this.device});
  final RegisteredDevice device;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: device.name),
    );
    if (name != null && name.trim().isNotEmpty) await ref.read(deviceRepositoryProvider).rename(device.id, name);
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${device.name}?'),
        content: const Text('The app forgets this device and its saved credentials. To use it again you will need to pair it again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(deviceRemovalProvider).remove(device);
    if (context.mounted) context.go('/devices');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final impl = ref.watch(moduleImplProvider(device.moduleId));
    final module = ref.watch(moduleEntryProvider(device.moduleId));
    final status = ref.watch(deviceLinkStatusProvider(device.id)).value ?? LinkStatus.disconnected;
    final moduleUsable = impl != null && (module?.isActive ?? false);
    final accent = ModuleIcon.accentOf(module?.manifest);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Device actions',
            onSelected: (v) => v == 'rename' ? _rename(context, ref) : _remove(context, ref),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'remove', child: Text('Remove device')),
            ],
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: OrbitBackdrop(
              accent: accent,
              center: const Offset(0.9, 0.2),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: contentInsets(context, top: kToolbarHeight, bottom: DaSpace.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ModuleIcon(manifest: module?.manifest, fallback: impl?.icon ?? Icons.devices_other, size: 72),
                          const SizedBox(width: DaSpace.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(device.name, style: context.text.headlineMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 2),
                                Text(
                                  '${module?.manifest.name ?? device.moduleId} · ${device.model}',
                                  style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
                                ),
                                const SizedBox(height: DaSpace.sm),
                                StatusPill.link(status),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: DaSpace.xl),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: moduleUsable ? () => context.push('/devices/${device.id}/control') : null,
                          icon: const Icon(Icons.tune),
                          label: Text(moduleUsable ? 'Open controls' : 'Module not active'),
                        ),
                      ),
                      if (!moduleUsable) ...[
                        const SizedBox(height: DaSpace.sm),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () => context.push('/explore/${device.moduleId}'),
                            child: const Text('Manage module'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: contentInsets(context, bottom: DaSpace.xxl),
            sliver: SliverList.list(
              children: [
                const SectionHeader(
                  'Details',
                  padding: EdgeInsets.only(top: DaSpace.lg, bottom: DaSpace.sm),
                ),
                DaGroup(
                  padding: const EdgeInsets.symmetric(horizontal: DaSpace.lg, vertical: DaSpace.xs),
                  children: [
                    InfoRow('Model', device.model, icon: Icons.memory),
                    InfoRow('Firmware', device.firmwareVersion ?? 'Unknown until connected', icon: Icons.developer_board),
                    if (device.batteryPct != null) InfoRow('Battery', '${device.batteryPct}%', icon: Icons.battery_std),
                    InfoRow('Connection', switch (device.transport) {
                      DeviceTransport.ble => 'Bluetooth LE',
                      DeviceTransport.wifiAccessPoint => 'Device Wi-Fi',
                      DeviceTransport.lan => 'Local network',
                      DeviceTransport.cloud => 'Cloud',
                      DeviceTransport.usb => 'USB',
                    }, icon: Icons.settings_input_antenna),
                    InfoRow('Last connected', timeAgo(device.lastConnectedAt), icon: Icons.schedule),
                    InfoRow('Paired', timeAgo(device.createdAt), icon: Icons.link),
                  ],
                ),
                const SectionHeader(
                  'Module & ownership',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                DaGroup(
                  padding: const EdgeInsets.symmetric(horizontal: DaSpace.lg, vertical: DaSpace.xs),
                  children: [
                    InfoRow(
                      'Module',
                      '${module?.manifest.name ?? device.moduleId} ${module?.installedVersion ?? ''}'.trim(),
                      icon: Icons.extension_outlined,
                    ),
                    InfoRow('Ownership', switch (device.ownership) {
                      Ownership.local => 'This phone only (no DevoArc account)',
                      Ownership.pending => 'Waiting for verification',
                      Ownership.verified => 'Verified by DevoArc',
                    }, icon: Icons.verified_user_outlined),
                  ],
                ),
                const SectionHeader(
                  'Firmware updates',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                const InfoBanner(
                  icon: Icons.system_update_alt,
                  title: 'Not available yet',
                  text:
                      'Over-the-air updates need the DevoArc firmware service, which is not connected in this build. '
                      'Flash firmware with the tools in each product repository.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Owns its controller so it is disposed only after the dialog's exit animation finishes.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});
  final String initial;
  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename device'),
    content: TextField(
      controller: _ctl,
      autofocus: true,
      maxLength: 40,
      decoration: const InputDecoration(hintText: 'Name'),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(context, _ctl.text), child: const Text('Save')),
    ],
  );
}
