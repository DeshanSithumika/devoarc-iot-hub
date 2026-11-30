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

/// Hero tag shared by the Explore list card and the module details header.
String moduleHeroTag(String moduleId) => 'module-icon-$moduleId';

/// Module catalogue: bundled modules merged with the published (GitHub / platform) catalogue.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});
  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _search = TextEditingController();
  String _query = '';
  String? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    unawaited(HapticFeedback.selectionClick());
    await ref.read(moduleCatalogProvider.notifier).refreshRemote();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(moduleCatalogProvider);
    final pad = contentInsets(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Explore')),
      body: catalog.when(
        loading: () => const SkeletonList(),
        error: (e, _) => ErrorState(message: 'Could not load modules: $e', onRetry: () => ref.invalidate(moduleCatalogProvider)),
        data: (entries) {
          final categories = {for (final e in entries) e.manifest.category}.toList()..sort();
          final q = _query.toLowerCase();
          final filtering = q.isNotEmpty || _category != null;
          final shown = entries.where((e) {
            final m = e.manifest;
            final matches =
                q.isEmpty ||
                m.name.toLowerCase().contains(q) ||
                m.tagline.toLowerCase().contains(q) ||
                m.category.toLowerCase().contains(q) ||
                m.publisher.toLowerCase().contains(q);
            return matches && (_category == null || m.category == _category);
          }).toList();
          final updates = entries.where((e) => e.state == ModuleInstallState.updateAvailable).toList();
          final featured = entries.where((e) => e.state == ModuleInstallState.available).firstOrNull;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: pad,
                  sliver: const SliverToBoxAdapter(child: CatalogSyncHeader()),
                ),
                SliverPadding(
                  padding: pad.copyWith(top: DaSpace.lg),
                  sliver: SliverToBoxAdapter(
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Search products and modules',
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(() {
                                  _search.clear();
                                  _query = '';
                                }),
                              ),
                      ),
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onChanged: (v) => setState(() => _query = v.trim()),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 56,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: pad.copyWith(top: DaSpace.md),
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: _category == null,
                          onSelected: (_) => setState(() => _category = null),
                        ),
                        for (final c in categories) ...[
                          const SizedBox(width: DaSpace.sm),
                          ChoiceChip(
                            label: Text(c),
                            selected: _category == c,
                            onSelected: (_) => setState(() => _category = _category == c ? null : c),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (!filtering && featured != null)
                  SliverPadding(
                    padding: pad.copyWith(top: DaSpace.lg),
                    sliver: SliverToBoxAdapter(
                      child: FadeSlideIn(child: _FeaturedCard(entry: featured)),
                    ),
                  ),
                if (!filtering && updates.isNotEmpty) ...[
                  SliverPadding(
                    padding: pad,
                    sliver: SliverToBoxAdapter(
                      child: SectionHeader(
                        'Updates available · ${updates.length}',
                        padding: const EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: pad,
                    sliver: SliverList.separated(
                      itemCount: updates.length,
                      separatorBuilder: (_, _) => const SizedBox(height: DaSpace.sm),
                      itemBuilder: (_, i) => _UpdateRow(entry: updates[i]),
                    ),
                  ),
                ],
                SliverPadding(
                  padding: pad,
                  sliver: SliverToBoxAdapter(
                    child: SectionHeader(
                      filtering ? 'Results · ${shown.length}' : 'All modules',
                      padding: const EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
                    ),
                  ),
                ),
                if (shown.isEmpty)
                  const SliverToBoxAdapter(
                    child: EmptyState(icon: Icons.search_off, title: 'Nothing found', message: 'Try a different search or category.'),
                  )
                else
                  SliverPadding(
                    padding: pad,
                    sliver: SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: DaSpace.sm),
                      itemBuilder: (_, i) => FadeSlideIn(
                        index: i,
                        child: ModuleCard(entry: shown[i], hero: true),
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: DaSpace.xxxl)),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// State of the published module catalogue (GitHub / platform), with a manual refresh.
class CatalogSyncHeader extends ConsumerWidget {
  const CatalogSyncHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(catalogSyncProvider);
    final since = s.lastSynced == null ? null : 'Updated ${timeAgo(s.lastSynced).toLowerCase()}';
    final (IconData icon, PillTone tone, String title, String body) = switch (s.status) {
      CatalogSyncStatus.disabled => (
        Icons.inventory_2_outlined,
        PillTone.muted,
        'Built-in modules',
        'Modules included with this version of the app.',
      ),
      CatalogSyncStatus.syncing => (
        Icons.sync,
        PillTone.info,
        'Checking for module updates…',
        since ?? 'Contacting the DevoArc module catalogue.',
      ),
      CatalogSyncStatus.upToDate => (
        Icons.verified_outlined,
        s.rejected > 0 ? PillTone.warn : PillTone.ok,
        'Module catalogue up to date',
        [since ?? 'Updated just now', ?s.message].join(' · '),
      ),
      CatalogSyncStatus.offline => (
        Icons.cloud_off_outlined,
        PillTone.warn,
        'Offline',
        [s.message ?? 'Showing modules from the last update.', ?since].join(' · '),
      ),
      CatalogSyncStatus.error => (Icons.error_outline, PillTone.error, 'Couldn\'t update modules', s.message ?? 'Pull down to try again.'),
    };
    final color = StatusPill.toneColor(context, tone);
    final canRefresh = s.status != CatalogSyncStatus.disabled && s.status != CatalogSyncStatus.syncing;
    return Semantics(
      container: true,
      label: '$title. $body',
      child: OrbitBackdrop(
        accent: color,
        center: const Offset(1.12, -0.35),
        borderRadius: BorderRadius.circular(DaRadius.lg),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(DaRadius.lg),
            border: Border.all(color: context.surfaces.hairline),
          ),
          padding: const EdgeInsets.fromLTRB(DaSpace.lg, DaSpace.lg, DaSpace.sm, DaSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ModuleGlyph(icon, size: 40, color: color),
                  const SizedBox(width: DaSpace.md),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: DaMotion.normal,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [...previous, ?current],
                      ),
                      child: Column(
                        key: ValueKey(s.status),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: context.text.titleMedium),
                          const SizedBox(height: 2),
                          Text(body, style: context.text.bodySmall),
                        ],
                      ),
                    ),
                  ),
                  if (canRefresh)
                    IconButton(
                      tooltip: 'Check for module updates',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        ref.read(moduleCatalogProvider.notifier).refreshRemote();
                      },
                      icon: const Icon(Icons.refresh),
                    ),
                ],
              ),
              if (s.status == CatalogSyncStatus.syncing) ...[
                const SizedBox(height: DaSpace.md),
                Padding(
                  padding: const EdgeInsets.only(right: DaSpace.sm),
                  child: ClipRRect(borderRadius: BorderRadius.circular(DaRadius.pill), child: const LinearProgressIndicator(minHeight: 3)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FeaturedCard extends ConsumerWidget {
  const _FeaturedCard({required this.entry});
  final ModuleEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = entry.manifest;
    final icon = ref.watch(moduleImplProvider(m.moduleId))?.icon ?? Icons.extension_outlined;
    final accent = ModuleIcon.accentOf(m) ?? context.colors.primary;
    return Semantics(
      button: true,
      label: 'Featured: ${m.name}. ${m.tagline}',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          context.push('/explore/${m.moduleId}');
        },
        child: OrbitBackdrop(
          accent: accent,
          center: const Offset(0.85, 0.3),
          borderRadius: BorderRadius.circular(DaRadius.xl),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(DaRadius.xl),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            padding: const EdgeInsets.all(DaSpace.xl),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('FEATURED · ${m.category.toUpperCase()}', style: context.text.labelSmall?.copyWith(color: accent)),
                      const SizedBox(height: DaSpace.sm),
                      Text(m.name, style: context.text.headlineSmall),
                      const SizedBox(height: DaSpace.xs),
                      Text(m.tagline, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant), maxLines: 3),
                      const SizedBox(height: DaSpace.lg),
                      Row(
                        children: [
                          Text('View module', style: context.text.labelLarge?.copyWith(color: accent)),
                          const SizedBox(width: DaSpace.xs),
                          Icon(Icons.arrow_forward, size: 18, color: accent),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: DaSpace.lg),
                ModuleIcon(manifest: m, fallback: icon, size: 72),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateRow extends ConsumerWidget {
  const _UpdateRow({required this.entry});
  final ModuleEntry entry;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = entry.manifest;
    final icon = ref.watch(moduleImplProvider(m.moduleId))?.icon ?? Icons.extension_outlined;
    return DaCard(
      accent: context.colors.primary,
      onTap: () => context.push('/explore/${m.moduleId}'),
      semanticLabel: '${m.name} update from ${entry.installedVersion} to ${m.version}',
      child: Row(
        children: [
          ModuleIcon(manifest: m, fallback: icon, size: 40),
          const SizedBox(width: DaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.name, style: context.text.titleMedium),
                Text('${entry.installedVersion} → ${m.version}', style: context.text.bodySmall?.copyWith(fontFeatures: DaFonts.tabular)),
              ],
            ),
          ),
          const StatusPill('Update', tone: PillTone.accent, icon: Icons.arrow_upward),
        ],
      ),
    );
  }
}

class ModuleCard extends ConsumerWidget {
  const ModuleCard({super.key, required this.entry, this.hero = false});
  final ModuleEntry entry;

  /// Only one card per module per screen may carry the Hero tag.
  final bool hero;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = entry.manifest;
    final icon = ref.watch(moduleImplProvider(m.moduleId))?.icon ?? Icons.extension_outlined;
    return DaCard(
      accent: ModuleIcon.accentOf(m),
      onTap: () => context.push('/explore/${m.moduleId}'),
      semanticLabel: '${m.name}, ${entry.state.label}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ModuleIcon(manifest: m, fallback: icon, size: 52, heroTag: hero ? moduleHeroTag(m.moduleId) : null),
          const SizedBox(width: DaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.name, style: context.text.titleMedium, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(m.tagline, style: context.text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: DaSpace.sm),
                Wrap(
                  spacing: DaSpace.xs,
                  runSpacing: DaSpace.xs,
                  children: [
                    ModuleStatePill(entry.state),
                    if (m.releaseStatus == ReleaseStatus.testing)
                      const StatusPill('Testing', tone: PillTone.warn, icon: Icons.science_outlined),
                    if (entry.origin == ModuleOrigin.remote)
                      const StatusPill('From catalogue', tone: PillTone.info, icon: Icons.cloud_done_outlined),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: DaSpace.md),
            child: Icon(Icons.chevron_right, color: context.colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class ModuleStatePill extends StatelessWidget {
  const ModuleStatePill(this.state, {super.key});
  final ModuleInstallState state;
  @override
  Widget build(BuildContext context) => StatusPill(
    state.label,
    tone: switch (state) {
      ModuleInstallState.installed => PillTone.ok,
      ModuleInstallState.updateAvailable => PillTone.accent,
      ModuleInstallState.downloading => PillTone.info,
      ModuleInstallState.incompatible || ModuleInstallState.failed => PillTone.error,
      ModuleInstallState.disabled => PillTone.warn,
      ModuleInstallState.available => PillTone.muted,
    },
    pulse: state == ModuleInstallState.downloading,
  );
}
