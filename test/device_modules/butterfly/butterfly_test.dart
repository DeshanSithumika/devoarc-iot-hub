import 'dart:async';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/app/theme/app_theme.dart';
import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/device_modules/butterfly/butterfly_providers.dart';
import 'package:devoarc_iot_hub/device_modules/butterfly/data/butterfly_link.dart';
import 'package:devoarc_iot_hub/device_modules/butterfly/data/butterfly_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/butterfly/presentation/butterfly_home_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_transport.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:devoarc_iot_hub/features/devices/domain/registered_device.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Granted extends ButterflyPermissions {
  const _Granted();
  @override
  Future<bool> granted() async => true;
  @override
  Future<bool> request() async => true;
}

/// Software butterfly: records control writes and lets the test push status frames / drop the link.
class FakeButterfly implements BleTransport {
  final writes = <Uint8List>[];
  final _conn = StreamController<bool>.broadcast();
  final _status = StreamController<Uint8List>.broadcast();
  int connectCalls = 0, failConnects = 0;
  Uint8List statusFrame = status(state: 0, source: 0);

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
    expect(characteristic, ButterflyUuids.control);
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

void main() {
  group('protocol (must match bf_phone.h / bf_protocol.h)', () {
    test('control frame layout', () {
      const c = ButterflyControl(throttle: 1, steer: -1, pitch: 0.5, armed: true, glide: true);
      expect(c.encode(258), [0xB7, 255, 0x81, 64, 0x03, 2]); // steer -127 = 0x81, seq wraps
      expect(ButterflyControl.idle.encode(0), [0xB7, 0, 0, 0, 0, 0]);
      expect(const ButterflyControl(throttle: 3, steer: 9).encode(0).sublist(1, 3), [255, 127], reason: 'clamped');
    });

    test('status frame decode', () {
      final s = ButterflyStatus.decode(FakeButterfly.status(mv: 3750, state: 3, source: 2, flags: 3))!;
      expect(s.version, 1);
      expect(s.batteryMv, 3750);
      expect(s.state, FlightState.failsafeGlide);
      expect(s.source, ControlSource.phone);
      expect(s.radioOk, isTrue);
      expect(s.remoteLinked, isTrue);
      expect(s.batteryPct, 50);
      expect(ButterflyStatus.decode(FakeButterfly.status(mv: 120))!.hasBattery, isFalse, reason: 'no divider fitted');
    });

    test('rejects foreign or malformed frames', () {
      expect(ButterflyStatus.decode(Uint8List.fromList([0xB7, 1, 0, 0])), isNull);
      expect(ButterflyStatus.decode(Uint8List.fromList([0x00, 1, 0, 0, 0, 0, 0])), isNull);
      expect(ButterflyStatus.decode(FakeButterfly.status(state: 9)), isNull);
      expect(ButterflyStatus.decode(FakeButterfly.status(source: 7)), isNull);
    });
  });

  group('ButterflyLink', () {
    late FakeButterfly ble;
    late ButterflyLink link;

    setUp(() {
      ble = FakeButterfly();
      link = ButterflyLink(
        transport: ble,
        bleId: 'AA:BB',
        deviceId: 'dev1',
        period: const Duration(milliseconds: 10),
        reconnectDelay: const Duration(milliseconds: 20),
      );
    });
    tearDown(() => link.dispose());

    test('connects, reads status and streams control frames', () async {
      final hub = <LinkStatus>[];
      final sub = ButterflyStatusHub.instance.watch('dev1').listen(hub.add);
      await link.connect();
      expect(link.status, LinkStatus.connected);
      expect(link.telemetry?.state, FlightState.disarmed);

      link.control = const ButterflyControl(armed: true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(ble.writes.length, greaterThanOrEqualTo(3));
      expect(ble.writes.last[4], 0x01, reason: 'armed flag sent');
      final seqs = ble.writes.map((w) => w[5]).toList();
      expect(seqs.toSet().length, seqs.length, reason: 'sequence increments');

      ble.push(FakeButterfly.status(state: 1, source: 2));
      await Future<void>.delayed(Duration.zero);
      expect(link.telemetry?.state, FlightState.flapping);
      expect(link.telemetry?.phoneInControl, isTrue);

      link.stop();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(ble.writes.last.sublist(1, 5), [0, 0, 0, 0], reason: 'STOP: throttle 0, disarmed');
      await sub.cancel();
      expect(hub, contains(LinkStatus.connected));
    });

    test('stops sending when the link drops and reconnects by itself', () async {
      await link.connect();
      ble.drop();
      await Future<void>.delayed(Duration.zero);
      expect(link.status, LinkStatus.reconnecting);
      final n = ble.writes.length;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(ble.writes.length, n, reason: 'no frames while down');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(link.status, LinkStatus.connected);
      expect(ble.connectCalls, 2);
    });

    test('keeps retrying when the butterfly is out of range', () async {
      ble.failConnects = 2;
      await link.connect();
      expect(link.status, LinkStatus.reconnecting);
      expect(link.error, 'out of range');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(link.status, LinkStatus.connected);
      expect(ble.connectCalls, 3);
    });

    test('a user disconnect stops frames and does not reconnect', () async {
      await link.connect();
      await link.disconnect();
      final n = ble.writes.length;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(ble.writes.length, n);
      expect(link.status, LinkStatus.disconnected);
      expect(ble.connectCalls, 1);
    });
  });

  group('control screen', () {
    final device = RegisteredDevice(
      id: 'ui1',
      moduleId: kButterflyModuleId,
      name: 'Butterfly 1BDC',
      model: kButterflyModel,
      hardwareId: 'AA:BB',
      transport: DeviceTransport.ble,
      ownership: Ownership.local,
      createdAt: DateTime(2026),
    );

    Future<FakeButterfly> pump(WidgetTester t) async {
      final ble = FakeButterfly();
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            butterflyTransportProvider.overrideWithValue(ble),
            butterflyPermissionsProvider.overrideWithValue(const _Granted()),
            deviceProvider('ui1').overrideWith((ref) => Stream.value(device)),
          ],
          child: MaterialApp(theme: AppTheme.dark(), home: ButterflyHomeScreen(device: device)),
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

      // Throttle up: ARM is refused in the app (the firmware refuses it too).
      await t.drag(find.byType(Slider), const Offset(0, -60));
      await t.pump();
      expect(find.text('Throttle to 0'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Throttle to 0')).onPressed, isNull);

      // Back to zero: ARM works and the frames carry the armed flag.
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
      expect(find.textContaining('radio remote has priority'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Arm')).onPressed, isNull);
      await close(t);
    });
  });
}

