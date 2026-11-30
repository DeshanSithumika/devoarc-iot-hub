import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../core/widgets/orbit_backdrop.dart';
import '../../devices/data/device_repository.dart';
import '../../modules/data/module_repository.dart';

/// Account hub. Sign-in, orders, warranty and support need the DevoArc platform backend, which was
/// not found in the repository; those entries are shown as unavailable instead of faked.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(appConfigProvider);
    final devices = ref.watch(devicesProvider).value?.length ?? 0;
    final modules = ref.watch(activeModulesProvider).length;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: OrbitBackdrop(
              center: const Offset(0.95, 0.1),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: contentInsets(context, top: DaSpace.lg, bottom: DaSpace.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Account', style: context.text.headlineMedium),
                      const SizedBox(height: DaSpace.xl),
                      Row(
                        children: [
                          const ModuleGlyph(Icons.person_outline, size: 60),
                          const SizedBox(width: DaSpace.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(cfg.cloudEnabled ? 'Not signed in' : 'Local mode', style: context.text.titleLarge),
                                const SizedBox(height: 2),
                                Text(
                                  cfg.cloudEnabled ? 'Sign in to sync your devices.' : 'Your devices are saved on this phone only.',
                                  style: context.text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: DaSpace.lg),
                      Row(
                        children: [
                          Expanded(
                            child: StatTile(value: '$devices', label: devices == 1 ? 'Device' : 'Devices'),
                          ),
                          Expanded(
                            child: StatTile(value: '$modules', label: modules == 1 ? 'Module' : 'Modules'),
                          ),
                          Expanded(
                            child: StatTile(value: cfg.coreVersion, label: 'App'),
                          ),
                        ],
                      ),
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
                const SizedBox(height: DaSpace.lg),
                const InfoBanner(
                  icon: Icons.cloud_off_outlined,
                  title: 'DevoArc account not connected',
                  text:
                      'An account adds backup, ownership verification, orders, warranty and support. Pairing and control '
                      'work locally, and nothing about you or your devices leaves this phone.',
                ),
                const SectionHeader(
                  'Devices and modules',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                DaGroup(
                  children: [
                    _Tile(icon: Icons.devices_other, title: 'My devices', onTap: () => context.go('/devices')),
                    _Tile(icon: Icons.extension_outlined, title: 'Installed modules', onTap: () => context.push('/account/modules')),
                  ],
                ),
                const SectionHeader(
                  'Purchases and help',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                const DaGroup(
                  children: [
                    _Tile(icon: Icons.receipt_long_outlined, title: 'My orders', subtitle: 'Needs a DevoArc account'),
                    _Tile(icon: Icons.verified_user_outlined, title: 'Warranty', subtitle: 'Needs a DevoArc account'),
                    _Tile(icon: Icons.support_agent_outlined, title: 'Support tickets', subtitle: 'Needs a DevoArc account'),
                  ],
                ),
                const SectionHeader(
                  'App',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                DaGroup(
                  children: [
                    _Tile(icon: Icons.tune, title: 'Settings', onTap: () => context.push('/account/settings')),
                    _Tile(
                      icon: Icons.info_outline,
                      title: 'About',
                      subtitle: 'Version ${cfg.coreVersion} · ${cfg.environment}',
                      onTap: () => showAboutDialog(
                        context: context,
                        applicationName: 'DevoArc IoT Hub',
                        applicationVersion: cfg.coreVersion,
                        applicationLegalese: 'One app for every DevoArc device.',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, this.subtitle, this.onTap});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    enabled: onTap != null,
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: onTap == null ? const Icon(Icons.lock_outline, size: 18) : const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}
