import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/widgets/da_widgets.dart';
import '../data/event_log.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static (IconData, PillTone) _style(EventKind k) => switch (k) {
    EventKind.deviceConnected => (Icons.link, PillTone.ok),
    EventKind.deviceDisconnected => (Icons.link_off, PillTone.muted),
    EventKind.devicePaired => (Icons.add_link, PillTone.accent),
    EventKind.deviceRemoved => (Icons.delete_outline, PillTone.muted),
    EventKind.moduleInstalled => (Icons.extension, PillTone.accent),
    EventKind.moduleRemoved => (Icons.extension_off_outlined, PillTone.muted),
    EventKind.deviceAlert => (Icons.warning_amber, PillTone.warn),
  };

  static String _clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(eventsProvider);
    final log = ref.read(eventLogProvider);
    final hasItems = (events.value ?? const []).isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alerts'),
        actions: [
          if (ref.watch(unreadCountProvider) > 0) TextButton(onPressed: log.markAllRead, child: const Text('Mark all read')),
          if (hasItems)
            IconButton(
              tooltip: 'Clear all alerts',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Clear all alerts?'),
                    content: const Text('This removes the alert history on this phone.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
                    ],
                  ),
                );
                if (ok == true) await log.clear();
              },
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: events.when(
        loading: () => const SkeletonList(count: 5),
        error: (e, _) => ErrorState(message: '$e'),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none,
              title: 'All quiet',
              message: 'Device connections, pairing and module changes will show up here.',
            );
          }
          final now = DateTime.now();
          final startOfDay = DateTime(now.year, now.month, now.day);
          final today = list.where((e) => !e.at.isBefore(startOfDay)).toList();
          final earlier = list.where((e) => e.at.isBefore(startOfDay)).toList();
          final pad = contentInsets(context);
          Widget group(String title, List<AppEvent> items) => SliverMainAxisGroup(
            slivers: [
              SliverPadding(
                padding: pad,
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    title,
                    padding: const EdgeInsets.only(top: DaSpace.lg, bottom: DaSpace.sm),
                  ),
                ),
              ),
              SliverPadding(
                padding: pad,
                sliver: SliverToBoxAdapter(
                  child: DaGroup(
                    children: [for (final e in items) _EventRow(event: e, style: _style(e.kind), clock: _clock(e.at))],
                  ),
                ),
              ),
            ],
          );
          return CustomScrollView(
            slivers: [
              if (today.isNotEmpty) group('Today', today),
              if (earlier.isNotEmpty) group('Earlier', earlier),
              const SliverToBoxAdapter(child: SizedBox(height: DaSpace.xxl)),
            ],
          );
        },
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.style, required this.clock});
  final AppEvent event;
  final (IconData, PillTone) style;
  final String clock;

  @override
  Widget build(BuildContext context) {
    final color = StatusPill.toneColor(context, style.$2);
    final e = event;
    return InkWell(
      onTap: e.deviceId == null ? null : () => context.push('/devices/${e.deviceId}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: DaSpace.lg, vertical: DaSpace.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModuleGlyph(style.$1, size: 40, color: color),
            const SizedBox(width: DaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.title, style: context.text.bodyLarge?.copyWith(fontWeight: e.read ? FontWeight.w500 : FontWeight.w700)),
                  if (e.body.isNotEmpty) Text(e.body, style: context.text.bodySmall),
                  const SizedBox(height: 2),
                  Text('${timeAgo(e.at)} · $clock', style: context.text.bodySmall?.copyWith(fontFeatures: DaFonts.tabular)),
                ],
              ),
            ),
            if (!e.read)
              Semantics(
                label: 'Unread',
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, left: DaSpace.sm),
                  child: Icon(Icons.circle, size: 9, color: context.colors.primary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
