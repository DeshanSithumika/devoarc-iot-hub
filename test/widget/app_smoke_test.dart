import 'package:devoarc_iot_hub/app/app.dart';
import 'package:devoarc_iot_hub/core/connectivity/connectivity.dart';
import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/core/storage/app_database.dart';
import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:devoarc_iot_hub/device_modules/registry.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:devoarc_iot_hub/features/devices/domain/registered_device.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_repository.dart';
import 'package:devoarc_iot_hub/features/settings/app_preferences.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:devoarc_iot_hub/features/devices/presentation/add_device_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import 'dart:io';

import 'package:devoarc_iot_hub/features/marketplace/presentation/explore_screen.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_catalog_source.dart';

import '../features/modules_test.dart' show FakeModule;

/// Reads the real bundled catalogue synchronously (asset I/O does not complete under the
/// widget tester's fake clock).
class FileCatalogSource implements ModuleCatalogSource {
  @override
  bool get requiresSignature => false;
  @override
  Future<List<Map<String, Object?>>> load() async {
    final raw = jsonDecode(File('assets/modules/catalog.json').readAsStringSync()) as Map<String, Object?>;
    return [for (final m in raw['modules']! as List<Object?>) (m! as Map).cast<String, Object?>()];
  }
}

/// Software-only UI tests with fake modules: no Bluetooth, Wi-Fi or hardware involved.
void main() {
  late AppDatabase db;

  Future<ProviderContainer> pumpApp(WidgetTester tester, {bool onboarded = true}) async {
    // Run with the OS "reduce motion" flag: exercises that path and keeps ambient animations
    // (onboarding orbit, shimmer) from blocking pumpAndSettle.
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    // A real phone viewport (iPhone 15-class, 390×844 logical) instead of the 800×600 default.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({if (onboarded) 'hub.onboardingDone': true});
    final prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        secureStoreProvider.overrideWithValue(MemorySecureStore()),
        onlineProvider.overrideWith((ref) => Stream.value(true)),
        platformNameProvider.overrideWithValue('android'),
        moduleCatalogSourceProvider.overrideWithValue(FileCatalogSource()),
        moduleImplementationsProvider.overrideWithValue({
          'devoarc.orbitdrive': FakeModule('devoarc.orbitdrive'),
          'devoarc.bodycam': FakeModule('devoarc.bodycam'),
        }),
      ],
    );
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const DevoArcHubApp()));
    await tester.pumpAndSettle();
    return container;
  }

  Finder card(String name) => find.widgetWithText(ModuleCard, name);

  Finder nav(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  Future<void> tearDownApp(WidgetTester tester, ProviderContainer c) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    // Drift cancels stream queries on a timer; advance fake time so close() can complete.
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  }

  testWidgets('first run shows onboarding, finishing it lands on Home', (tester) async {
    final c = await pumpApp(tester, onboarded: false);
    expect(find.text('One app for every DevoArc device'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('DevoArc IoT Hub'), findsOneWidget);
    expect(find.text('Set up your first device'), findsOneWidget);
    await tearDownApp(tester, c);
  });

  testWidgets('bottom navigation reaches every tab with useful empty states', (tester) async {
    final c = await pumpApp(tester);
    expect(find.text('Local mode: devices are saved on this phone only.'), findsOneWidget);

    await tester.tap(nav('Devices'));
    await tester.pumpAndSettle();
    expect(find.text('No devices yet'), findsOneWidget);

    await tester.tap(nav('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Built-in modules'), findsOneWidget, reason: 'no remote catalogue configured in tests');
    await tester.scrollUntilVisible(card('OrbitDrive'), 200, scrollable: find.byType(Scrollable).first);
    expect(card('OrbitDrive'), findsOneWidget);
    expect(card('BodyCam'), findsOneWidget);
    expect(find.text('MiniCam (Kids)'), findsNothing, reason: 'DRAFT modules are hidden');

    await tester.tap(nav('Alerts'));
    await tester.pumpAndSettle();
    expect(find.text('All quiet'), findsOneWidget);

    await tester.tap(nav('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Local mode'), findsOneWidget);
    await tearDownApp(tester, c);
  });

  testWidgets('install a module from Explore, then Add device on its page goes straight to its pairing', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(nav('Explore'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(card('BodyCam'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(card('BodyCam')); // clear of the bottom navigation bar
    await tester.pumpAndSettle();
    await tester.tap(card('BodyCam'));
    await tester.pumpAndSettle();
    expect(find.text('Built into this app · checksum verified'), findsNothing, reason: 'below the fold');
    await tester.tap(find.text('Install module'));
    await tester.pumpAndSettle();
    expect(find.text('Add a device'), findsOneWidget);

    // from the module's own page: no product chooser, that module's pairing flow opens directly on top
    // (this test's fake module pairs with an empty page)
    await tester.tap(find.text('Add a device'));
    await tester.pumpAndSettle();
    expect(find.text('What are you adding?', skipOffstage: false), findsNothing);
    expect(find.byType(AddDeviceScreen), findsNothing, reason: 'covered by the pairing flow');
    expect(find.byType(AddDeviceScreen, skipOffstage: false), findsOneWidget);

    // cancelling the pairing returns to the module page, not to a product list
    Navigator.of(tester.element(find.byType(AddDeviceScreen, skipOffstage: false)), rootNavigator: true).pop();
    await tester.pumpAndSettle();
    expect(find.byType(AddDeviceScreen, skipOffstage: false), findsNothing);
    expect(find.text('Add a device'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // the general Add device (Devices tab) still lists only installed modules
    await tester.tap(nav('Devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add device').first);
    await tester.pumpAndSettle();
    expect(find.text('What are you adding?'), findsOneWidget);
    expect(find.text('BodyCam'), findsOneWidget);
    expect(find.text('OrbitDrive'), findsNothing, reason: 'not installed');
    await tearDownApp(tester, c);
  });

  testWidgets('device details show facts and support rename', (tester) async {
    final c = await pumpApp(tester);
    final d = await c
        .read(deviceRepositoryProvider)
        .register(
          const PairedDevice(
            moduleId: 'devoarc.bodycam',
            name: 'BodyCam 7F3A',
            model: 'ESP32-CAM',
            hardwareId: 'ssid',
            transport: DeviceTransport.wifiAccessPoint,
            firmwareVersion: '1.0.0',
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(nav('Devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BodyCam 7F3A'));
    await tester.pumpAndSettle();
    expect(find.text('Device Wi-Fi'), findsOneWidget);
    expect(find.text('This phone only (no DevoArc account)'), findsOneWidget);
    expect(find.text('Module not active'), findsOneWidget, reason: 'module not installed yet');

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Helmet cam');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await c.read(deviceRepositoryProvider).get(d.id))!.name, 'Helmet cam');
    await tearDownApp(tester, c);
  });
}
