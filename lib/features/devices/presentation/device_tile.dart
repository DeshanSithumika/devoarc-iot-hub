import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../core/widgets/module_icon.dart';
import '../../modules/data/module_repository.dart';
import '../domain/registered_device.dart';
import 'device_providers.dart';

/// Device row used on Home and Devices: icon, name, model · battery · last seen, live status.
class DeviceTile extends ConsumerWidget {
  const DeviceTile(this.device, {super.key});
  final RegisteredDevice device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final impl = ref.watch(moduleImplProvider(device.moduleId));
    final manifest = ref.watch(moduleEntryProvider(device.moduleId))?.manifest;
    final status = ref.watch(deviceLinkStatusProvider(device.id)).value ?? LinkStatus.disconnected;
    final meta = [
      device.model,
      if (device.batteryPct != null) '${device.batteryPct}% battery',
      status == LinkStatus.connected ? 'Live now' : 'Seen ${timeAgo(device.lastConnectedAt).toLowerCase()}',
    ];
    return DaCard(
      onTap: () => context.push('/devices/${device.id}'),
      semanticLabel: '${device.name}, ${status.label}',
      padding: const EdgeInsets.fromLTRB(DaSpace.lg, DaSpace.md, DaSpace.md, DaSpace.md),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              ModuleIcon(manifest: manifest, fallback: impl?.icon ?? Icons.devices_other, size: 48),
              Positioned(right: -2, bottom: -2, child: _LiveDot(status: status)),
            ],
          ),
          const SizedBox(width: DaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(device.name, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  meta.join(' · '),
                  style: context.text.bodySmall?.copyWith(fontFeatures: DaFonts.tabular),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: DaSpace.sm),
                StatusPill.link(status),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot({required this.status});
  final LinkStatus status;
  @override
  Widget build(BuildContext context) {
    final on = status == LinkStatus.connected;
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: DaMotion.normal,
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? context.status.ok : context.status.muted,
          border: Border.all(color: context.colors.surfaceContainerLow, width: 2.5),
        ),
      ),
    );
  }
}
