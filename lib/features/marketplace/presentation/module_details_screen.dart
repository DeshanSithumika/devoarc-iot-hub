import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../core/widgets/module_icon.dart';
import '../../../core/widgets/orbit_backdrop.dart';
import '../../devices/presentation/device_providers.dart';
import '../../modules/data/module_repository.dart';
import '../../modules/domain/module_manifest.dart';
import 'explore_screen.dart';

class ModuleDetailsScreen extends ConsumerStatefulWidget {
  const ModuleDetailsScreen({super.key, required this.moduleId});
  final String moduleId;
  @override
  ConsumerState<ModuleDetailsScreen> createState() => _ModuleDetailsScreenState();
}

class _ModuleDetailsScreenState extends ConsumerState<ModuleDetailsScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(ModuleCatalog c) op, String done) async {
    unawaited(HapticFeedback.selectionClick());
    setState(() => _busy = true);
    try {
      await op(ref.read(moduleCatalogProvider.notifier));
      _snack(done);
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _confirmRemove(ModuleEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${e.manifest.name}?'),
        content: const Text('The module is deactivated and removed from this phone. Devices that use it must be removed first.'),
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
    if (ok == true) await _run((c) => c.uninstall(e.manifest.moduleId), 'Module removed');
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(moduleEntryProvider(widget.moduleId));
    if (entry == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ref.watch(moduleCatalogProvider).isLoading
            ? const LoadingView()
            : const EmptyState(
                icon: Icons.extension_off_outlined,
                title: 'Module not found',
                message: 'It is not in this app\'s catalogue.',
              ),
      );
    }
    final m = entry.manifest;
    final icon = ref.watch(moduleImplProvider(m.moduleId))?.icon ?? Icons.extension_outlined;
    final accent = ModuleIcon.accentOf(m) ?? context.colors.primary;
    final id = m.moduleId;
    final canDisable = entry.state == ModuleInstallState.installed || entry.state == ModuleInstallState.updateAvailable;
    final canRemove = entry.isInstalled || entry.installedVersion != null;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          if (!_busy && (canDisable || canRemove))
            PopupMenuButton<String>(
              tooltip: 'More actions',
              onSelected: (v) => v == 'disable' ? _run((c) => c.setEnabled(id, false), 'Module disabled') : _confirmRemove(entry),
              itemBuilder: (_) => [
                if (canDisable) const PopupMenuItem(value: 'disable', child: Text('Disable module')),
                if (canRemove) const PopupMenuItem(value: 'remove', child: Text('Remove module')),
              ],
            ),
        ],
      ),
      bottomNavigationBar: _ActionBar(busy: _busy, children: _actions(entry, id)),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: OrbitBackdrop(
              accent: accent,
              center: const Offset(0.9, 0.15),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: contentInsets(context, top: kToolbarHeight, bottom: DaSpace.xl),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ModuleIcon(manifest: m, fallback: icon, size: 84, heroTag: moduleHeroTag(id)),
                      const SizedBox(width: DaSpace.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.category.toUpperCase(), style: context.text.labelSmall?.copyWith(color: accent)),
                            const SizedBox(height: 2),
                            Text(m.name, style: context.text.headlineMedium),
                            const SizedBox(height: 2),
                            Text(
                              '${m.publisher} · v${m.version}${entry.installedVersion != null && entry.installedVersion != m.version ? ' (installed ${entry.installedVersion})' : ''}',
                              style: context.text.bodyMedium?.copyWith(
                                color: context.colors.onSurfaceVariant,
                                fontFeatures: DaFonts.tabular,
                              ),
                            ),
                            const SizedBox(height: DaSpace.md),
                            Wrap(
                              spacing: DaSpace.xs,
                              runSpacing: DaSpace.xs,
                              children: [
                                ModuleStatePill(entry.state),
                                if (m.releaseStatus == ReleaseStatus.testing)
                                  const StatusPill('Testing build', tone: PillTone.warn, icon: Icons.science_outlined),
                                if (m.releaseStatus == ReleaseStatus.deprecated) const StatusPill('Deprecated', tone: PillTone.warn),
                                if (entry.origin == ModuleOrigin.remote)
                                  const StatusPill('From catalogue', tone: PillTone.info, icon: Icons.cloud_done_outlined),
                              ],
                            ),
                          ],
                        ),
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
                if (entry.reason != null) ...[
                  const SizedBox(height: DaSpace.lg),
                  InfoBanner(icon: Icons.block, title: 'Can\'t be activated', text: entry.reason!, tone: PillTone.error),
                ],
                const SectionHeader(
                  'About',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                Text(m.tagline, style: context.text.titleMedium),
                const SizedBox(height: DaSpace.sm),
                Text(m.description, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
                if (m.supportedFeatures.isNotEmpty) ...[
                  const SectionHeader(
                    'Features',
                    padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                  ),
                  Wrap(
                    spacing: DaSpace.sm,
                    runSpacing: DaSpace.sm,
                    children: [for (final f in m.supportedFeatures) Chip(label: Text(_featureLabel(f)))],
                  ),
                ],
                const SectionHeader(
                  'Compatibility',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                DaGroup(
                  padding: const EdgeInsets.symmetric(horizontal: DaSpace.lg, vertical: DaSpace.xs),
                  children: [
                    InfoRow('Devices', m.supportedDeviceModels.join('\n'), icon: Icons.memory),
                    InfoRow(
                      'Platforms',
                      m.supportedPlatforms.map((p) => p == 'ios' ? 'iOS' : 'Android').join(', '),
                      icon: Icons.phone_iphone,
                    ),
                    InfoRow('Requires app', '${m.minimumCoreVersion} or newer', icon: Icons.system_update),
                    InfoRow(
                      'Connection',
                      m.communicationProtocols.isEmpty ? '—' : m.communicationProtocols.map((p) => '${p.name} v${p.version}').join('\n'),
                      icon: Icons.settings_input_antenna,
                    ),
                    if (m.requiredPermissions.isNotEmpty)
                      InfoRow('Permissions', m.requiredPermissions.map(_featureLabel).join('\n'), icon: Icons.privacy_tip_outlined),
                  ],
                ),
                if (m.hardwareNotes.isNotEmpty) ...[
                  const SectionHeader(
                    'Hardware notes',
                    padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                  ),
                  for (final n in m.hardwareNotes) ...[
                    InfoBanner(icon: Icons.memory, text: n, tone: PillTone.warn),
                    const SizedBox(height: DaSpace.sm),
                  ],
                ],
                if (m.releaseNotes.isNotEmpty) ...[
                  SectionHeader(
                    'What\'s new in ${m.version}',
                    padding: const EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                  ),
                  Text(m.releaseNotes, style: context.text.bodyMedium),
                ],
                const SectionHeader(
                  'Integrity',
                  padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                ),
                _IntegrityCard(entry: entry),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(ModuleEntry entry, String id) => switch (entry.state) {
    ModuleInstallState.available || ModuleInstallState.failed => [
      FilledButton.icon(
        onPressed: () => _run((c) => c.install(id), '${entry.manifest.name} installed'),
        icon: const Icon(Icons.download),
        label: Text(entry.state == ModuleInstallState.failed ? 'Retry install' : 'Install module'),
      ),
    ],
    ModuleInstallState.updateAvailable => [
      FilledButton.icon(
        onPressed: () => _run((c) => c.install(id), 'Updated to ${entry.manifest.version}'),
        icon: const Icon(Icons.system_update),
        label: Text('Update to ${entry.manifest.version}'),
      ),
      OutlinedButton(onPressed: () => context.push('/devices/add?module=$id'), child: const Text('Add a device')),
    ],
    ModuleInstallState.installed => [
      FilledButton.icon(onPressed: () => context.push('/devices/add?module=$id'), icon: const Icon(Icons.add), label: const Text('Add a device')),
    ],
    ModuleInstallState.disabled => [
      FilledButton.icon(
        onPressed: () => _run((c) => c.setEnabled(id, true), 'Module enabled'),
        icon: const Icon(Icons.power_settings_new),
        label: const Text('Enable'),
      ),
    ],
    ModuleInstallState.downloading => const [],
    ModuleInstallState.incompatible => const [],
  };

  static String _featureLabel(String f) {
    final parts = f.split(':');
    final base = parts.first.replaceAllMapped(RegExp('([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}');
    const acronyms = {'qr': 'QR', 'gps': 'GPS', 'wifi': 'Wi-Fi', 'lan': 'LAN', 'ble': 'BLE', 'usb': 'USB'};
    final words = base.toLowerCase().split(' ').map((w) => acronyms[w] ?? w).toList();
    final first = words.first;
    words[0] = acronyms.containsValue(first) ? first : first[0].toUpperCase() + first.substring(1);
    final label = words.join(' ');
    return parts.length > 1 ? '$label (${parts[1] == 'ios' ? 'iOS' : 'Android'} only)' : label;
  }
}

/// Sticky bottom bar with the primary action(s), or progress while an operation runs.
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.busy, required this.children});
  final bool busy;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!busy && children.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: context.surfaces.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: contentInsets(context, top: DaSpace.md, bottom: DaSpace.md),
          child: AnimatedSwitcher(
            duration: DaMotion.normal,
            child: busy
                ? const SizedBox(
                    key: ValueKey('busy'),
                    height: 52,
                    child: Center(child: LinearProgressIndicator(minHeight: 3)),
                  )
                : Row(
                    key: const ValueKey('actions'),
                    children: [
                      for (var i = 0; i < children.length; i++) ...[
                        if (i > 0) const SizedBox(width: DaSpace.sm),
                        Expanded(flex: i == 0 ? 3 : 2, child: children[i]),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _IntegrityCard extends StatelessWidget {
  const _IntegrityCard({required this.entry});
  final ModuleEntry entry;

  @override
  Widget build(BuildContext context) {
    final remote = entry.origin == ModuleOrigin.remote;
    final checksum = entry.manifest.checksum;
    return DaGroup(
      padding: const EdgeInsets.all(DaSpace.lg),
      children: [
        Row(
          children: [
            Icon(Icons.verified_user_outlined, color: context.status.ok),
            const SizedBox(width: DaSpace.md),
            Expanded(
              child: Text(
                remote ? 'Signed by the DevoArc catalogue key · verified' : 'Built into this app · checksum verified',
                style: context.text.titleSmall,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: DaSpace.md),
          child: SelectableText(
            checksum.length > 27 ? '${checksum.substring(0, 27)}…' : checksum,
            style: context.text.bodySmall?.copyWith(fontFamily: 'monospace', fontFeatures: DaFonts.tabular),
          ),
        ),
      ],
    );
  }
}
