// End-to-end: real app, real network, real GitHub catalogue. Run on a device/simulator:
//   flutter test integration_test/github_catalog_test.dart -d <device> --dart-define-from-file=config/dev.json
import 'package:devoarc_iot_hub/app/app.dart';
import 'package:devoarc_iot_hub/core/api/api_client.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_icon_loader.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_repository.dart';
import 'package:devoarc_iot_hub/features/settings/app_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('modules are downloaded from GitHub, verified and shown in Explore', (tester) async {
    SharedPreferences.setMockInitialValues({'hub.onboardingDone': true});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    final cfg = c.read(appConfigProvider);
    expect(cfg.modulesUrl, contains('DeshanSithumika/devoarc-modules'), reason: 'run with --dart-define-from-file=config/dev.json');

    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const DevoArcHubApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Explore')));

    // Wait (real time) for the network sync.
    for (var i = 0; i < 60 && c.read(catalogSyncProvider).status != CatalogSyncStatus.upToDate; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (c.read(catalogSyncProvider).status == CatalogSyncStatus.error) break;
    }
    final sync = c.read(catalogSyncProvider);
    expect(sync.status, CatalogSyncStatus.upToDate, reason: sync.message);
    expect(sync.rejected, 0);

    final entries = c.read(moduleCatalogProvider).value!;
    for (final id in ['devoarc.orbitdrive', 'devoarc.bodycam']) {
      final e = entries.firstWhere((e) => e.manifest.moduleId == id);
      expect(e.origin, ModuleOrigin.remote, reason: '$id should come from GitHub');
      expect(e.manifest.version, '1.0.1');
      final icon = await c.read(moduleIconProvider((e.manifest.iconUrl!, e.manifest.iconSha256!)).future);
      expect(icon, isNotNull, reason: '$id icon must download and match its signed hash');
    }

    await tester.pumpAndSettle();
    // Hold the Explore screen briefly so a screenshot can be taken from the host.
    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.text('BodyCam').last);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
  });
}
