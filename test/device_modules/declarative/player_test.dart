import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/app/theme/app_theme.dart';
import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/device_modules/declarative/declarative_module.dart';
import 'package:devoarc_iot_hub/device_modules/declarative/declarative_providers.dart';
import 'package:devoarc_iot_hub/device_modules/declarative/runtime/declarative_link.dart';
import 'package:devoarc_iot_hub/device_modules/declarative/spec/runtime_spec.dart';
import 'package:devoarc_iot_hub/device_modules/declarative/ui/module_icons.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_transport.dart';
import 'package:devoarc_iot_hub/device_modules/registry.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:devoarc_iot_hub/features/devices/domain/registered_device.dart';
import 'package:devoarc_iot_hub/features/modules/domain/module_manifest.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> butterflyJson() => {
  ...(jsonDecode(File('test/fixtures/butterfly_manifest.json').readAsStringSync()) as Map).cast<String, Object?>(),
  'checksum': 'sha256:test',
};

ModuleManifest butterflyManifest() => ModuleManifest.fromJson(butterflyJson());

/// Software butterfly: records control writes; the test pushes status frames and drops the link.
class FakeButterfly implements BleTransport {
  final writes = <Uint8List>[];
  final _conn = StreamController<bool>.broadcast();
  final _status = StreamController<Uint8List>.broadcast();
  int connectCalls = 0, failConnects = 0;
  Uint8List statusFrame = status();

  static Uint8List status({int version = 1, int mv = 3900, int state = 0, int source = 0, int flags = 1}) {
    final b = ByteData(7)
      ..setUint8(0, 0xB7)
      ..setUint8(1, version)
      ..setUint16(2, mv, Endian.little)
      ..setUint8(4, state)
      ..setUint8(5, source)
      ..setUint8(6, flags);
    return b.buffer.asUint8List();
  }

  void push(Uint8List f) => _status.add(f);
  void drop() => _conn.add(false);

  @override
  Future<void> connect(String id, {required Duration timeout}) async {
    connectCalls++;
    if (failConnects > 0) {
      failConnects--;
      throw DeviceLinkException('out of range');
    }
  }

  @override
  Future<void> write(String id, String service, String characteristic, Uint8List value, {required bool withResponse}) async {
    writes.add(value);
  }

  @override
  Future<Uint8List> read(String id, String service, String characteristic) async => statusFrame;
  @override
  Stream<Uint8List> notifications(String id, String service, String characteristic) => _status.stream;
  @override
  Stream<bool> connectionChanges(String id) => _conn.stream;
  @override
  Future<void> discoverServices(String id) async {}
  @override
  Future<void> disconnect(String id) async {}
  @override
  Stream<BleAdapterState> get adapterState => const Stream.empty();
  @override
  Future<BleAdapterState> currentAdapterState() async => BleAdapterState.ready;
  @override
  Stream<BleScanResult> get scanResults => const Stream.empty();
  @override
  Future<void> startScan(String serviceUuid) async {}
  @override
  Future<void> stopScan() async {}
  @override
  Future<int> requestMtu(String id, int mtu) async => 23;
  @override
  Future<int> readRssi(String id) async => -50;
}

class _Granted extends BlePermissions {
  const _Granted();
  @override
  Future<bool> granted() async => true;
  @override
  Future<bool> request() async => true;
}

void main() {
  test('icon catalogue matches the names modules may use', () {
    expect(moduleIcons.keys.toSet(), iconNames);
  });

  group('ModuleResolver', () {
    test('built-in code wins; otherwise a valid runtime makes a declarative module', () {
      final builtIns = ProviderContainer().read(moduleImplementationsProvider);
      final r = ModuleResolver.resolve(builtIns, butterflyManifest());
      expect(r.module, isA<DeclarativeModule>());
      expect(r.module!.moduleId, 'devoarc.bionic_butterfly');
      expect(r.module!.icon, Icons.flutter_dash);
    });

    test('no runtime, a newer spec, or an invalid one: not installable, with the reason', () {
      final noRuntime = ModuleManifest.fromJson({...butterflyJson(), 'runtime': <String, Object?>{}, 'checksum': 'sha256:a'});
      expect(ModuleResolver.resolve(const {}, noRuntime).problem, contains('newer version of the app'));

      final newer = ModuleManifest.fromJson({
        ...butterflyJson(),
        'runtime': <String, Object?>{...(butterflyJson()['runtime']! as Map).cast<String, Object?>(), 'specVersion': 9},
        'checksum': 'sha256:b',
      });
      expect(ModuleResolver.resolve(const {}, newer).problem, contains('newer version of the app'));

      final broken = ModuleManifest.fromJson({
        ...butterflyJson(),
        'runtime': <String, Object?>{
          ...(butterflyJson()['runtime']! as Map).cast<String, Object?>(),
          'screen': [
            {'type': 'warp'},
          ],
        },
        'checksum': 'sha256:c',
      });
      expect(ModuleResolver.resolve(const {}, broken).problem, contains('definition is invalid'));
    });
  });

  group('DeclarativeLink (butterfly definition)', () {
    late FakeButterfly ble;
    late DeclarativeLink link;
    late RuntimeSpec spec;

    setUp(() {
      ble = FakeButterfly();
      final raw = (butterflyJson()['runtime']! as Map).cast<String, Object?>();
      spec = RuntimeSpec.parse({
        ...raw,
        'transport': {...(raw['transport']! as Map), 'reconnectDelayMs': 200},
      });
      link = DeclarativeLink(spec: spec, transport: ble, bleId: 'AA:BB', deviceId: 'dev1');
    });
    tearDown(() => link.dispose());

    test('connects, reads status, streams control frames at the module\'s period', () async {
      final hub = <LinkStatus>[];
      final sub = DeclarativeStatusHub.instance.watch('dev1').listen(hub.add);
      await link.connect();
      expect(link.status, LinkStatus.connected);
      expect(link.lookup('flightStateLabel'), 'Disarmed');

      link.set({'armed': true});
      await Future<void>.delayed(const Duration(milliseconds: 130));
      expect(ble.writes.length, greaterThanOrEqualTo(3));
      expect(ble.writes.last[4], 0x01, reason: 'armed flag sent');
      final seqs = ble.writes.map((w) => w[5]).toList();
      expect(seqs.toSet().length, seqs.length, reason: 'sequence increments');

      ble.push(FakeButterfly.status(state: 1, source: 2));
      await Future<void>.delayed(Duration.zero);
      expect(link.lookup('flightStateLabel'), 'Flapping');

      link.set({'throttle': 5, 'steer': -3});
      expect(link.lookup('throttle'), 1, reason: 'coerced to the declared range');
      expect(link.lookup('steer'), -1);
      await sub.cancel();
      expect(hub, contains(LinkStatus.connected));
    });

    test('stops sending when the link drops, reconnects, and applies onReconnect rules', () async {
      await link.connect();
      link.set({'armed': true});
      ble.drop();
      await Future<void>.delayed(Duration.zero);
      expect(link.status, LinkStatus.reconnecting);
      final n = ble.writes.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(ble.writes.length, n, reason: 'no frames while down');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(link.status, LinkStatus.connected);
      expect(link.lookup('armed'), isTrue, reason: 'short drop-out (<2.5 s): stays armed');
    });

    test('keeps retrying when the device is out of range', () async {
      ble.failConnects = 1;
      await link.connect();
      expect(link.status, LinkStatus.reconnecting);
      expect(link.error, 'out of range');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(link.status, LinkStatus.connected);
    });

    test('button actions read the old state before applying (toggle)', () async {
      await link.connect();
      final arm = spec.screen.firstWhere((w) => w.type == 'row').children.first;
      link.set({'glide': true});
      link.run(arm.actions);
      expect(link.lookup('armed'), isTrue);
      expect(link.lookup('glide'), isFalse);
      link.run(arm.actions);
      expect(link.lookup('armed'), isFalse);
    });
  });

  group('generated screen (butterfly definition)', () {
    final device = RegisteredDevice(
      id: 'ui1',
      moduleId: 'devoarc.bionic_butterfly',
      name: 'Butterfly 1BDC',
      model: 'ESP32-C3',
      hardwareId: 'AA:BB',
      transport: DeviceTransport.ble,
      ownership: Ownership.local,
      createdAt: DateTime(2026),
    );

    Future<FakeButterfly> pump(WidgetTester t) async {
      final ble = FakeButterfly();
      final module = ModuleResolver.resolve(const {}, butterflyManifest()).module!;
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            declarativeTransportProvider.overrideWithValue(ble),
            blePermissionsProvider.overrideWithValue(const _Granted()),
            deviceProvider('ui1').overrideWith((ref) => Stream.value(device)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Builder(builder: (c) => module.buildDeviceHome(c, device)),
          ),
        ),
      );
      await t.pump();
      await t.pump();
      return ble;
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    }

    testWidgets('connects, arms only at zero throttle, and Stop disarms', (t) async {
      final ble = await pump(t);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Disarmed'), findsOneWidget);
      expect(find.text('3.90 V'), findsOneWidget);
      expect(find.text('BATTERY 67%'), findsOneWidget);

      await t.drag(find.byType(Slider), const Offset(0, -60));
      await t.pump();
      expect(find.text('Throttle to 0'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Throttle to 0')).onPressed, isNull);

      await t.drag(find.byType(Slider), const Offset(0, 400));
      await t.pump();
      await t.tap(find.text('Arm'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Armed'), findsOneWidget);
      expect(ble.writes.last[4] & 1, 1);

      await t.tap(find.text('Stop'));
      await t.pump(const Duration(milliseconds: 100));
      expect(ble.writes.last.sublist(1, 5), [0, 0, 0, 0]);
      expect(find.text('Arm'), findsOneWidget);
      await close(t);
    });

    testWidgets('remote in control: phone controls are locked', (t) async {
      final ble = await pump(t);
      ble.push(FakeButterfly.status(state: 1, source: 1, flags: 3));
      await t.pump();
      expect(find.text('Remote in control'), findsOneWidget);
      expect(find.text('Linked'), findsOneWidget);
      expect(find.textContaining('radio remote has priority'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Arm')).onPressed, isNull);
      await close(t);
    });
  });
}
