import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/modules/data/module_repository.dart';
import '../features/settings/app_preferences.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class DevoArcHubApp extends ConsumerWidget {
  const DevoArcHubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Load the module catalogue at start so installed modules are activated (e.g. OrbitDrive
    // reconnects to its display) without the user opening Explore first.
    ref.watch(moduleCatalogProvider);
    return MaterialApp.router(
      title: 'DevoArc IoT Hub',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
