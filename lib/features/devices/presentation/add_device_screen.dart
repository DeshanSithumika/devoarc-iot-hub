import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../core/widgets/module_icon.dart';
import '../../modules/data/module_repository.dart';
import '../../notifications/data/event_log.dart';
import '../data/device_repository.dart';
import '../domain/registered_device.dart';
import 'device_providers.dart';

/// Step 1 of pairing: choose the product. Each module then runs its own hardware-specific flow
/// (BLE scan + passkey, QR + Wi-Fi join…) and returns a [PairedDevice], which Core registers.
///
/// With [moduleId] (opened from that module's page) the chooser is skipped: the module's pairing flow starts at once,
/// and cancelling it goes straight back to where the user came from. If that module is not installed and enabled,
/// the normal chooser is shown instead.
class AddDeviceScreen extends ConsumerStatefulWidget {
  const AddDeviceScreen({super.key, this.moduleId});
  final String? moduleId;
  @override
  ConsumerState<AddDeviceScreen> createState() => _AddDeviceScreenState();
}

class _AddDeviceScreenState extends ConsumerState<AddDeviceScreen> {
  bool _registering = false;

  /// True while the module given by [AddDeviceScreen.moduleId] is being paired directly (chooser hidden).
  bool _direct = false;

  @override
  void initState() {
    super.initState();
    final id = widget.moduleId;
    if (id != null && ref.read(activeModulesProvider).any((e) => e.manifest.moduleId == id) && ref.read(moduleImplProvider(id)) != null) {
      _direct = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pair(id);
      });
    }
  }

  Future<void> _pair(String moduleId) async {
    final impl = ref.read(moduleImplProvider(moduleId));
    if (impl == null) return;
    final paired = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<PairedDevice>(MaterialPageRoute(builder: impl.buildPairingFlow, fullscreenDialog: true));
    if (!mounted) return;
    if (paired == null) {
      if (_direct) context.pop();                 // cancelled: back to the module's page, not to a product list
      return;
    }
    if (_direct) setState(() => _direct = false);   // any error below is shown on the normal screen
    if (paired.moduleId != moduleId) {
      _snack('Pairing returned a device for a different module. Nothing was registered.');
      return;
    }
    setState(() => _registering = true);
    try {
      final device = await ref.read(deviceRepositoryProvider).register(paired);
      await ref.read(eventLogProvider).add(EventKind.devicePaired, '${device.name} paired', deviceId: device.id);
      if (mounted) context.pushReplacement('/devices/${device.id}');
    } catch (e) {
      _snack('Could not save the device: $e');
    } finally {
      if (mounted) setState(() => _registering = false);
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(moduleCatalogProvider);
    final active = ref.watch(activeModulesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Add device')),
      body: _registering
          ? const LoadingView(label: 'Registering device…')
          : _direct
          ? const LoadingView(label: 'Starting pairing…')
          : catalog.isLoading
          ? const SkeletonList(count: 2)
          : ListView(
              padding: contentInsets(context, top: DaSpace.sm, bottom: DaSpace.xxl),
              children: [
                const _StepHeader(),
                const SizedBox(height: DaSpace.xl),
                Text('What are you adding?', style: context.text.headlineSmall),
                const SizedBox(height: DaSpace.xs),
                Text(
                  'Pick the product. Its module guides you through pairing the physical device.',
                  style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
                ),
                const SizedBox(height: DaSpace.xl),
                if (active.isEmpty)
                  EmptyState(
                    icon: Icons.extension_outlined,
                    title: 'No modules installed',
                    message: 'Install the module for your product from Explore, then come back here.',
                    action: FilledButton(onPressed: () => context.go('/explore'), child: const Text('Open Explore')),
                  ),
                for (var i = 0; i < active.length; i++) ...[
                  FadeSlideIn(
                    index: i,
                    child: _ProductCard(entry: active[i], onTap: () => _pair(active[i].manifest.moduleId)),
                  ),
                  const SizedBox(height: DaSpace.sm),
                ],
                if (active.isNotEmpty) ...[
                  const SizedBox(height: DaSpace.lg),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => context.go('/explore'),
                      icon: const Icon(Icons.storefront_outlined),
                      label: const Text('Product not listed? Find its module in Explore'),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _ProductCard extends ConsumerWidget {
  const _ProductCard({required this.entry, required this.onTap});
  final ModuleEntry entry;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = entry.manifest;
    final transports = m.communicationProtocols
        .map(
          (p) => switch (p.transport) {
            'ble' => 'Bluetooth',
            'wifiAccessPoint' => 'Wi-Fi',
            'lan' => 'Local network',
            'cloud' => 'Cloud',
            _ => p.transport,
          },
        )
        .toSet();
    return DaCard(
      accent: ModuleIcon.accentOf(m),
      onTap: onTap,
      semanticLabel: 'Pair a ${m.name}',
      child: Row(
        children: [
          ModuleIcon(manifest: m, fallback: ref.watch(moduleImplProvider(m.moduleId))?.icon ?? Icons.devices_other, size: 52),
          const SizedBox(width: DaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.name, style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(m.tagline, style: context.text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                if (transports.isNotEmpty) ...[
                  const SizedBox(height: DaSpace.sm),
                  Text('Pairs over ${transports.join(' + ')}', style: context.text.labelMedium?.copyWith(color: context.colors.primary)),
                ],
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// Choose product → Pair hardware → Ready.
class _StepHeader extends StatelessWidget {
  const _StepHeader();
  @override
  Widget build(BuildContext context) {
    const steps = ['Choose product', 'Pair', 'Ready'];
    return Semantics(
      label: 'Step 1 of 3: choose product',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i < steps.length - 1 ? DaSpace.sm : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: i == 0 ? context.colors.primary : context.colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(DaRadius.pill),
                      ),
                    ),
                    const SizedBox(height: DaSpace.xs),
                    Text(
                      steps[i],
                      style: context.text.labelMedium?.copyWith(color: i == 0 ? context.colors.onSurface : context.colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
