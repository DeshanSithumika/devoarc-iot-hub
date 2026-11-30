import 'dart:convert';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/app/theme/app_theme.dart';
import 'package:devoarc_iot_hub/core/widgets/module_icon.dart';
import 'package:devoarc_iot_hub/features/marketplace/presentation/explore_screen.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_icon_loader.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_repository.dart';
import 'package:devoarc_iot_hub/features/modules/domain/module_manifest.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FixedSync extends CatalogSyncNotifier {
  _FixedSync(this.value);
  final CatalogSync value;
  @override
  CatalogSync build() => value;
}

ModuleManifest manifest({String? iconUrl, String? iconSha256, String? accent}) => ModuleManifest(
  moduleId: 'devoarc.test',
  productId: 'p',
  name: 'Test Module',
  category: 'Test',
  tagline: 't',
  description: 'd',
  version: '1.0.0',
  minimumCoreVersion: '1.0.0',
  supportedPlatforms: const ['android', 'ios'],
  supportedDeviceModels: const ['M'],
  checksum: 'sha256:00',
  releaseStatus: ReleaseStatus.released,
  iconUrl: iconUrl,
  iconSha256: iconSha256,
  accentColor: accent,
);

// 1×1 transparent PNG.
final _png = Uint8List.fromList(
  base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII='),
);

Widget _host(Widget child, List<Object> overrides) => ProviderScope(
  overrides: overrides.cast(),
  child: MaterialApp(
    theme: AppTheme.dark(),
    home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

void main() {
  group('Explore catalogue sync header', () {
    Future<void> pumpSync(WidgetTester t, CatalogSync s) async {
      await t.pumpWidget(_host(const CatalogSyncHeader(), [catalogSyncProvider.overrideWith(() => _FixedSync(s))]));
      await t.pump();
    }

    testWidgets('disabled: built-in modules, no refresh button', (t) async {
      await pumpSync(t, const CatalogSync(CatalogSyncStatus.disabled));
      expect(find.text('Built-in modules'), findsOneWidget);
      expect(find.byTooltip('Check for module updates'), findsNothing);
    });

    testWidgets('syncing: progress bar and no refresh button', (t) async {
      await pumpSync(t, const CatalogSync(CatalogSyncStatus.syncing));
      expect(find.text('Checking for module updates…'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.byTooltip('Check for module updates'), findsNothing);
    });

    testWidgets('up to date: shows last sync time and rejected-manifest warning', (t) async {
      await pumpSync(
        t,
        CatalogSync(
          CatalogSyncStatus.upToDate,
          lastSynced: DateTime.now().subtract(const Duration(minutes: 5)),
          rejected: 1,
          message: '1 module(s) failed verification and were ignored.',
        ),
      );
      expect(find.text('Module catalogue up to date'), findsOneWidget);
      expect(find.textContaining('Updated 5 min ago'), findsOneWidget);
      expect(find.textContaining('failed verification'), findsOneWidget);
      expect(find.byTooltip('Check for module updates'), findsOneWidget);
    });

    testWidgets('offline shows the cached-catalogue message', (t) async {
      await pumpSync(t, const CatalogSync(CatalogSyncStatus.offline, message: 'Offline. Showing modules from the last update.'));
      expect(find.text('Offline'), findsOneWidget);
      expect(find.textContaining('Showing modules from the last update'), findsOneWidget);
    });

    testWidgets('error shows the reason and allows retry', (t) async {
      await pumpSync(t, const CatalogSync(CatalogSyncStatus.error, message: 'Module catalogue not found at the configured address.'));
      expect(find.text('Couldn\'t update modules'), findsOneWidget);
      expect(find.text('Module catalogue not found at the configured address.'), findsOneWidget);
      expect(find.byTooltip('Check for module updates'), findsOneWidget);
    });
  });

  group('ModuleIcon', () {
    testWidgets('without a published icon shows the fallback glyph', (t) async {
      await t.pumpWidget(
        _host(
          ModuleIcon(
            manifest: manifest(accent: '#F2A33A'),
            fallback: Icons.videocam_outlined,
          ),
          const [],
        ),
      );
      expect(find.byIcon(Icons.videocam_outlined), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('falls back when the icon cannot be verified', (t) async {
      final m = manifest(iconUrl: 'https://example.com/i.png', iconSha256: 'a' * 64);
      await t.pumpWidget(
        _host(ModuleIcon(manifest: m, fallback: Icons.trip_origin), [moduleIconProvider.overrideWith((ref, key) async => null)]),
      );
      await t.pump();
      expect(find.byIcon(Icons.trip_origin), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('shows the verified icon bytes', (t) async {
      final m = manifest(iconUrl: 'https://example.com/i.png', iconSha256: 'a' * 64);
      await t.pumpWidget(
        _host(ModuleIcon(manifest: m, fallback: Icons.trip_origin), [moduleIconProvider.overrideWith((ref, key) async => _png)]),
      );
      await t.pump();
      await t.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.trip_origin), findsNothing);
    });

    test('accent colour parsing accepts only #RRGGBB', () {
      expect(ModuleIcon.accentOf(manifest(accent: '#1CC6B4')), const Color(0xFF1CC6B4));
      expect(ModuleIcon.accentOf(manifest(accent: 'teal')), isNull);
      expect(ModuleIcon.accentOf(manifest()), isNull);
    });
  });
}
