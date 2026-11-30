// QA-only entry point for visual review on a simulator (never shipped):
//   flutter build ios --simulator --debug -t test/widget/qa/preview_main.dart
// Skips onboarding, installs the BodyCam module, registers one demo device record (no hardware,
// no secrets), then walks through the main screens in dark and light mode, 6 s per step.
import 'dart:async';

import 'package:devoarc_iot_hub/app/app.dart';
import 'package:devoarc_iot_hub/app/router/app_router.dart';
import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:devoarc_iot_hub/features/devices/domain/registered_device.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_repository.dart';
import 'package:devoarc_iot_hub/features/settings/app_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('hub.onboardingDone', true);
  await prefs.setString('hub.themeMode', 'dark');
  final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  runApp(UncontrolledProviderScope(container: c, child: const DevoArcHubApp()));

  await c.read(moduleCatalogProvider.future);
  final entry = c.read(moduleEntryProvider('devoarc.bodycam'));
  if (entry != null && !entry.isInstalled) await c.read(moduleCatalogProvider.notifier).install('devoarc.bodycam');
  final d = await c.read(deviceRepositoryProvider).register(
    const PairedDevice(
      moduleId: 'devoarc.bodycam',
      name: 'Helmet cam',
      model: 'ESP32-CAM',
      hardwareId: 'qa-preview',
      transport: DeviceTransport.wifiAccessPoint,
      firmwareVersion: '1.0.0',
    ),
  );

  final steps = <(String, ThemeMode)>[
    ('/home', ThemeMode.dark),
    ('/devices', ThemeMode.dark),
    ('/explore', ThemeMode.dark),
    ('/explore/devoarc.orbitdrive', ThemeMode.dark),
    ('/devices/${d.id}', ThemeMode.dark),
    ('/notifications', ThemeMode.dark),
    ('/account', ThemeMode.dark),
    ('/devices/add', ThemeMode.dark),
    ('/home', ThemeMode.light),
    ('/explore', ThemeMode.light),
    ('/explore/devoarc.bodycam', ThemeMode.light),
  ];
  await Future<void>.delayed(const Duration(seconds: 4));
  for (final (route, mode) in steps) {
    await c.read(themeModeProvider.notifier).set(mode);
    c.read(routerProvider).go(route);
    debugPrint('QA_STEP $route ${mode.name}');
    await Future<void>.delayed(const Duration(seconds: 6));
  }
}
