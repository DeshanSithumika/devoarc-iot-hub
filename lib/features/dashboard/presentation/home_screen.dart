import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/connectivity/connectivity.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../core/widgets/module_icon.dart';
import '../../../core/widgets/orbit_backdrop.dart';
import '../../devices/data/device_repository.dart';
import '../../devices/domain/registered_device.dart';
import '../../devices/presentation/device_providers.dart';
import '../../devices/presentation/device_tile.dart';
import '../../modules/data/module_repository.dart';
import '../../modules/domain/module_manifest.dart';
import '../../notifications/data/event_log.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static String _greeting() {
    final h = DateTime.now().hour;
    return h < 12
        ? 'Good morning'
        : h < 18
        ? 'Good afternoon'
        : 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devicesAsync = ref.watch(devicesProvider);
    final devices = devicesAsync.value ?? const <RegisteredDevice>[];
    final modules = ref.watch(activeModulesProvider);
    final online = ref.watch(onlineProvider).value ?? true;
    final cloud = ref.watch(appConfigProvider).cloudEnabled;
    final unread = ref.watch(unreadCountProvider);
    final connected = devices.where((d) => ref.watch(deviceLinkStatusProvider(d.id)).value == LinkStatus.connected).length;
    final updates = (ref.watch(moduleCatalogProvider).value ?? const <ModuleEntry>[])
        .where((e) => e.state == ModuleInstallState.updateAvailable)
        .length;
    final recent = [...devices]..sort((a, b) => (b.lastConnectedAt ?? b.createdAt).compareTo(a.lastConnectedAt ?? a.createdAt));
    final pad = contentInsets(context);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _Hero(greeting: _greeting(), devices: devices.length, connected: connected, modules: modules.length, unread: unread),
          ),
          if (!online || !cloud || updates > 0)
            SliverPadding(
              padding: pad.copyWith(top: DaSpace.lg),
              sliver: SliverList.list(
                children: [
                  if (!online) ...[
                    const InfoBanner(
                      icon: Icons.cloud_off_outlined,
                      tone: PillTone.warn,
                      title: 'You are offline',
                      text: 'Nearby devices still work over Bluetooth and local Wi-Fi.',
                    ),
                    const SizedBox(height: DaSpace.sm),
                  ],
                  if (updates > 0) ...[
                    InfoBanner(
                      icon: Icons.system_update_alt,
                      tone: PillTone.accent,
                      title: updates == 1 ? '1 module update' : '$updates module updates',
                      text: 'New versions are ready to install.',
                      action: TextButton(onPressed: () => context.go('/explore'), child: const Text('Review')),
                    ),
                    const SizedBox(height: DaSpace.sm),
                  ],
                  if (!cloud)
                    InfoBanner(
                      icon: Icons.phone_iphone,
                      text: 'Local mode: devices are saved on this phone only.',
                      action: TextButton(onPressed: () => context.go('/account'), child: const Text('Why?')),
                    ),
                ],
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: pad,
              child: const SectionHeader(
                'Quick actions',
                padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
              ),
            ),
          ),
          SliverPadding(
            padding: pad,
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: _QuickAction(icon: Icons.add_link, label: 'Add device', onTap: () => context.push('/devices/add')),
                  ),
                  const SizedBox(width: DaSpace.sm),
                  Expanded(
                    child: _QuickAction(icon: Icons.storefront_outlined, label: 'Explore', onTap: () => context.go('/explore')),
                  ),
                  const SizedBox(width: DaSpace.sm),
                  Expanded(
                    child: _QuickAction(icon: Icons.extension_outlined, label: 'Modules', onTap: () => context.push('/account/modules')),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: pad,
              child: SectionHeader(
                'Your devices',
                padding: const EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                action: devices.isEmpty ? null : TextButton(onPressed: () => context.go('/devices'), child: const Text('See all')),
              ),
            ),
          ),
          if (devicesAsync.isLoading && devices.isEmpty)
            SliverPadding(
              padding: pad,
              sliver: const SliverToBoxAdapter(child: SkeletonTile()),
            )
          else if (devices.isEmpty)
            SliverPadding(
              padding: pad,
              sliver: const SliverToBoxAdapter(child: FadeSlideIn(child: _FirstRunCard())),
            )
          else
            SliverPadding(
              padding: pad,
              sliver: SliverList.separated(
                itemCount: recent.take(4).length,
                separatorBuilder: (_, _) => const SizedBox(height: DaSpace.sm),
                itemBuilder: (_, k) => FadeSlideIn(index: k, child: DeviceTile(recent[k])),
              ),
            ),
          if (modules.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: pad,
                child: SectionHeader(
                  'Installed modules',
                  padding: const EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                  action: TextButton(onPressed: () => context.push('/account/modules'), child: const Text('Manage')),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 132,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: pad,
                  itemCount: modules.length,
                  separatorBuilder: (_, _) => const SizedBox(width: DaSpace.sm),
                  itemBuilder: (_, k) => FadeSlideIn(
                    index: k,
                    child: _ModuleChipCard(entry: modules[k]),
                  ),
                ),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: DaSpace.xxxl)),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.greeting, required this.devices, required this.connected, required this.modules, required this.unread});
  final String greeting;
  final int devices, connected, modules, unread;

  @override
  Widget build(BuildContext context) {
    final summary = devices == 0 ? 'No devices yet' : '$devices ${devices == 1 ? 'device' : 'devices'} · $connected online';
    return OrbitBackdrop(
      center: const Offset(0.95, 0.0),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: contentInsets(context, top: DaSpace.lg, bottom: DaSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _BrandMark(),
                  const SizedBox(width: DaSpace.sm),
                  Text('DEVOARC', style: context.text.labelSmall?.copyWith(letterSpacing: 2.4, color: context.colors.onSurface)),
                  const Spacer(),
                  IconButton(
                    tooltip: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
                    onPressed: () => context.go('/notifications'),
                    icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_none)),
                  ),
                ],
              ),
              const SizedBox(height: DaSpace.xl),
              Text(greeting, style: context.text.bodyLarge?.copyWith(color: context.colors.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text('DevoArc IoT Hub', style: context.text.headlineLarge),
              const SizedBox(height: DaSpace.xs),
              Text(
                summary,
                style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant, fontFeatures: DaFonts.tabular),
              ),
              const SizedBox(height: DaSpace.xl),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: DaSpace.lg, vertical: DaSpace.md),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerLow.withValues(alpha: context.isDark ? 0.7 : 0.85),
                  borderRadius: BorderRadius.circular(DaRadius.lg),
                  border: Border.all(color: context.surfaces.hairline),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: StatTile(value: '$devices', label: devices == 1 ? 'Device' : 'Devices', icon: Icons.devices_other),
                    ),
                    _VRule(),
                    Expanded(
                      child: StatTile(
                        value: '$connected',
                        label: 'Online',
                        icon: Icons.sensors,
                        tone: connected > 0 ? PillTone.ok : PillTone.muted,
                      ),
                    ),
                    _VRule(),
                    Expanded(
                      child: StatTile(value: '$modules', label: modules == 1 ? 'Module' : 'Modules', icon: Icons.extension_outlined),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VRule extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 36,
    margin: const EdgeInsets.symmetric(horizontal: DaSpace.md),
    color: context.surfaces.hairline,
  );
}

/// Small brand mark: core + ring, matching the app icon.
class _BrandMark extends StatelessWidget {
  const _BrandMark();
  @override
  Widget build(BuildContext context) {
    final c = context.colors.primary;
    return ExcludeSemantics(
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c, width: 2),
        ),
        alignment: Alignment.center,
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c),
        ),
      ),
    );
  }
}

class _FirstRunCard extends StatelessWidget {
  const _FirstRunCard();

  @override
  Widget build(BuildContext context) => DaCard(
    highlight: true,
    onTap: () => context.push('/devices/add'),
    padding: const EdgeInsets.all(DaSpace.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ModuleGlyph(Icons.rocket_launch_outlined, size: 52),
        const SizedBox(height: DaSpace.lg),
        Text('Set up your first device', style: context.text.titleLarge),
        const SizedBox(height: DaSpace.xs),
        Text(
          'Three steps: install its module, pair the hardware, then control it from here.',
          style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
        ),
        const SizedBox(height: DaSpace.lg),
        const _Steps(),
        const SizedBox(height: DaSpace.lg),
        Row(
          children: [
            Text('Get started', style: context.text.labelLarge?.copyWith(color: context.colors.primary)),
            const SizedBox(width: DaSpace.xs),
            Icon(Icons.arrow_forward, size: 18, color: context.colors.primary),
          ],
        ),
      ],
    ),
  );
}

class _Steps extends StatelessWidget {
  const _Steps();
  @override
  Widget build(BuildContext context) {
    const steps = ['Install module', 'Pair device', 'Control'];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Icon(Icons.chevron_right, size: 16, color: context.colors.primary.withValues(alpha: 0.6)),
            ),
          Expanded(
            child: Column(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: context.colors.primaryContainer),
                  child: Text('${i + 1}', style: context.text.labelMedium?.copyWith(color: context.colors.onPrimaryContainer)),
                ),
                const SizedBox(height: 4),
                Text(steps[i], style: context.text.bodySmall, textAlign: TextAlign.center, maxLines: 2),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => DaCard(
    onTap: onTap,
    semanticLabel: label,
    padding: const EdgeInsets.symmetric(vertical: DaSpace.lg, horizontal: DaSpace.sm),
    child: Column(
      children: [
        ModuleGlyph(icon, size: 40),
        const SizedBox(height: DaSpace.sm),
        Text(label, style: context.text.labelLarge, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    ),
  );
}

class _ModuleChipCard extends ConsumerWidget {
  const _ModuleChipCard({required this.entry});
  final ModuleEntry entry;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = entry.manifest;
    final icon = ref.watch(moduleImplProvider(m.moduleId))?.icon ?? Icons.extension;
    return SizedBox(
      width: 168,
      child: DaCard(
        accent: ModuleIcon.accentOf(m),
        onTap: () => context.push('/explore/${m.moduleId}'),
        semanticLabel: '${m.name} module',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModuleIcon(manifest: m, fallback: icon, size: 36),
            const Spacer(),
            Text(m.name, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('v${entry.installedVersion ?? m.version}', style: context.text.bodySmall?.copyWith(fontFeatures: DaFonts.tabular)),
          ],
        ),
      ),
    );
  }
}
