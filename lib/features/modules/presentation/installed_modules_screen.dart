import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../marketplace/presentation/explore_screen.dart';
import '../data/module_repository.dart';

class InstalledModulesScreen extends ConsumerWidget {
  const InstalledModulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(moduleCatalogProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Installed modules')),
      body: catalog.when(
        loading: () => const SkeletonList(count: 2),
        error: (e, _) => ErrorState(message: '$e', onRetry: () => ref.invalidate(moduleCatalogProvider)),
        data: (all) {
          final installed = all.where((e) => e.isInstalled || e.installedVersion != null).toList();
          if (installed.isEmpty) {
            return EmptyState(
              icon: Icons.extension_outlined,
              title: 'No modules installed',
              message: 'Modules add support for a DevoArc product. Install one from Explore.',
              action: FilledButton(onPressed: () => context.go('/explore'), child: const Text('Open Explore')),
            );
          }
          return ListView.separated(
            padding: contentInsets(context, top: DaSpace.sm, bottom: DaSpace.xxl),
            itemCount: installed.length,
            separatorBuilder: (_, _) => const SizedBox(height: DaSpace.sm),
            itemBuilder: (_, i) => FadeSlideIn(
              index: i,
              child: ModuleCard(entry: installed[i]),
            ),
          );
        },
      ),
    );
  }
}
