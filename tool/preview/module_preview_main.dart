// DEV-ONLY visual preview of the OrbitDrive and BodyCam module screens. NOT part of the app:
// nothing in lib/ imports this file. All device data shown is SIMULATED:
//   - OrbitDrive: an in-process fake BLE transport (no radio).
//   - BodyCam: a fake camera HTTP API on 127.0.0.1:80 inside this process.
//
//   flutter run -d <simulator> -t tool/preview/module_preview_main.dart
//
// The preview cycles through the screens every PREVIEW_SECONDS (default 9) in dark, then light,
// so screenshots can be captured without touching the simulator.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/app/theme/app_theme.dart';
import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/core/storage/app_database.dart';
import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/bodycam_module.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/data/connection_store.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/presentation/screens/pairing_flow_screen.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/presentation/screens/recordings_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_transport.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbitdrive_module.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/device_scan_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:devoarc_iot_hub/features/devices/domain/registered_device.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_repository.dart';
import 'package:devoarc_iot_hub/features/settings/app_preferences.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test/device_modules/orbitdrive/fake_ble_transport.dart';

const _seconds = int.fromEnvironment('PREVIEW_SECONDS', defaultValue: 9);

/// Fake OrbitDrive with battery, Wi-Fi and power data in its STATUS characteristic.
class _PreviewOrbit extends FakeBleTransport {
  Timer? _adv;

  @override
  Future<Uint8List> read(String id, String service, String characteristic) async {
    if (characteristic == OrbitUuids.status) {
      return Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'v': 1,
            'power': {'pct': 78, 'measured': true, 'state': 'discharging', 'pm': 1},
            'wifi': {'st': 2, 'mode': 1, 'ip': '192.168.1.42', 'rssi': -58, 'host': 'orbitdrive-a1b2'},
          }),
        ),
      );
    }
    return super.read(id, service, characteristic);
  }

  @override
  Future<void> startScan(String serviceUuid) async {
    await super.startScan(serviceUuid);
    _adv?.cancel();
    var n = 0;
    _adv = Timer.periodic(const Duration(milliseconds: 700), (t) {
      if (!scanning || n++ > 6) return t.cancel();
      advertise(BleScanResult(id: 'SIM-ORBIT-02', name: 'OrbitDrive-7C1E', rssi: -58));
      if (n > 2) advertise(BleScanResult(id: 'SIM-ORBIT-03', name: 'OrbitDrive-02F9', rssi: -81));
    });
  }
}

/// The camera API always uses port 80, which is privileged on macOS. In this preview only, route
/// 127.0.0.1:80 to the fake camera on 127.0.0.1:8080.
class _PreviewHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (uri, proxyHost, proxyPort) =>
            Socket.startConnect(uri.host, uri.host == '127.0.0.1' && uri.port == 80 ? 8080 : uri.port);
}

/// Minimal fake of the BodyCam HTTP API (firmware/DevoArcBodyCam), recording in progress.
Future<HttpServer?> _fakeCamera() async {
  final started = DateTime.now().subtract(const Duration(seconds: 754));
  var recording = true;
  try {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8080);
    server.listen((req) async {
      final res = req.response..headers.contentType = ContentType.json;
      final path = req.uri.path;
      Object? body;
      if (path == '/api/ping') {
        res.headers.contentType = ContentType.text;
        res.write('DevoArc BodyCam (simulated)');
        await res.close();
        return;
      } else if (path == '/api/status') {
        body = {
          'device': 'DevoArc-BodyCam-7F3A',
          'version': '1.0.0',
          'state': recording ? 'RECORDING' : 'READY',
          'recording': recording,
          'currentFile': recording ? 'REC_0042.AVI' : '',
          'sessionSeconds': recording ? DateTime.now().difference(started).inSeconds : 0,
          'fps': 14.6,
          'targetFps': 15,
          'framesize': 'VGA',
          'quality': 12,
          'sd': {'mounted': true, 'totalMB': 30436, 'freeMB': 21870},
          'power': 'external',
          'timeSynced': true,
          'network': {},
        };
      } else if (path == '/api/record/start') {
        recording = true;
        body = {'state': 'RECORDING'};
      } else if (path == '/api/record/stop') {
        recording = false;
        body = {'state': 'READY'};
      } else if (path == '/api/files') {
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        body = [
          {'id': 'REC_0042.AVI', 'size': 48234567, 'modified': now, 'recording': recording},
          {'id': 'REC_0041.AVI', 'size': 157286400, 'modified': now - 3600},
          {'id': 'REC_0040.AVI', 'size': 104857600, 'modified': now - 86400},
          {'id': 'REC_0039.AVI', 'size': 9437184, 'modified': now - 2 * 86400},
        ];
      } else {
        body = {};
      }
      res.write(jsonEncode(body));
      await res.close();
    });
    return server;
  } catch (e) {
    print('fake camera could not bind 127.0.0.1:8080: $e');
    return null;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _PreviewHttp();
  await _fakeCamera();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('hub.onboardingDone', true);
  final orbit = _PreviewOrbit();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(AppDatabase(NativeDatabase.memory())),
      secureStoreProvider.overrideWithValue(MemorySecureStore()),
      orbitBleTransportProvider.overrideWithValue(orbit),
    ],
  );
  await c.read(moduleCatalogProvider.future);
  final cat = c.read(moduleCatalogProvider.notifier);
  await cat.install('devoarc.orbitdrive');
  await cat.install('devoarc.bodycam');
  final repo = c.read(deviceRepositoryProvider);
  final od = await repo.register(
    const PairedDevice(
      moduleId: 'devoarc.orbitdrive',
      name: 'Dash OrbitDrive',
      model: 'ESP32-C3 + GC9A01',
      hardwareId: 'SIM-ORBIT-01',
      transport: DeviceTransport.ble,
      firmwareVersion: '1.2.3',
    ),
  );
  final cam = await repo.register(
    const PairedDevice(
      moduleId: 'devoarc.bodycam',
      name: 'Helmet cam',
      model: 'ESP32-CAM',
      hardwareId: 'DevoArc-BodyCam-7F3A',
      transport: DeviceTransport.wifiAccessPoint,
      secrets: {BodyCamConnectionStore.secretToken: 'sim-token', BodyCamConnectionStore.secretApPassword: 'sim-password'},
    ),
  );
  await prefs.setString(BodyCamConnectionStore.prefKey(cam.id, 'host'), '127.0.0.1');
  final offline = await repo.register(
    const PairedDevice(
      moduleId: 'devoarc.bodycam',
      name: 'Bike cam',
      model: 'ESP32-CAM',
      hardwareId: 'DevoArc-BodyCam-02B1',
      transport: DeviceTransport.wifiAccessPoint,
      secrets: {BodyCamConnectionStore.secretToken: 'sim-token'},
    ),
  );
  await prefs.setString(BodyCamConnectionStore.prefKey(offline.id, 'host'), '10.255.255.1');
  final services = c.read(orbitServicesProvider);
  await services.start();
  await services.select(od);
  if (services.link.deviceId == null) services.link.connect(od.hardwareId, 'Dash OrbitDrive');

  final orbitModule = OrbitDriveModule(), camModule = BodyCamModule();
  final screens = <(String, WidgetBuilder)>[
    ('orbit-home', (ctx) => orbitModule.buildDeviceHome(ctx, od)),
    (
      'orbit-scan',
      (ctx) => DeviceScanScreen(
        onSelect: (_) {},
        onCancel: () {},
        stepper: const PreferredSize(
          preferredSize: Size.fromHeight(46),
          child: StepIndicator(steps: ['Permissions', 'Find', 'Connect', 'Pair'], current: 1),
        ),
      ),
    ),
    ('orbit-pairing', (ctx) => orbitModule.buildPairingFlow(ctx)),
    ('cam-home', (ctx) => camModule.buildDeviceHome(ctx, cam)),
    ('cam-offline', (ctx) => camModule.buildDeviceHome(ctx, offline)),
    ('cam-recordings', (ctx) => RecordingsScreen(deviceId: cam.id)),
    ('cam-pairing', (ctx) => const BodyCamPairingFlow()),
  ];
  runApp(
    UncontrolledProviderScope(
      container: c,
      child: _Preview(screens: screens),
    ),
  );
}

class _Preview extends StatefulWidget {
  const _Preview({required this.screens});
  final List<(String, WidgetBuilder)> screens;
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  int _i = 0;
  late final Timer _t;
  int get _n => widget.screens.length;

  @override
  void initState() {
    super.initState();
    print('PREVIEW 0 ${widget.screens[0].$1} dark');
    _t = Timer.periodic(const Duration(seconds: _seconds), (_) {
      setState(() => _i = (_i + 1) % (_n * 2));
      print('PREVIEW $_i ${widget.screens[_i % _n].$1} ${_i < _n ? 'dark' : 'light'}');
    });
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (name, builder) = widget.screens[_i % _n];
    return MaterialApp(
      key: ValueKey(_i),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _i < _n ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) =>
          Banner(message: 'SIMULATED', location: BannerLocation.topEnd, color: const Color(0xCCE8AA43), child: child!),
      home: Builder(key: ValueKey(name), builder: builder),
    );
  }
}
