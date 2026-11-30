// Outgoing command validation against the OrbitDrive manifest shipped in assets/modules/catalog.json.
import 'dart:convert';
import 'dart:io';

import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/command_gate.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/lan_client.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/gps_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/media_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/notification_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/orbit_sync.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/time_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/weather_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ble_transport.dart';

List<Map<String, Object?>> manifestCommands() {
  final catalog = jsonDecode(File('assets/modules/catalog.json').readAsStringSync()) as Map<String, Object?>;
  final orbit = (catalog['modules']! as List<Object?>).cast<Map<String, Object?>>().firstWhere(
    (m) => m['moduleId'] == 'devoarc.orbitdrive',
  );
  return (orbit['commands']! as List<Object?>).cast<Map<String, Object?>>();
}

const _tick = Duration(milliseconds: 30);

void main() {
  late List<Map<String, Object?>> cmds;
  setUpAll(() => cmds = manifestCommands());

  group('CommandGate', () {
    test('accepts declared commands with in-range values', () {
      final g = CommandGate(() => cmds);
      expect(g.check('SET_BRIGHTNESS', value: 60), isNull);
      expect(g.check('NEXT_SCREEN'), isNull);
      expect(g.check('IDENTIFY'), isNull);
    });

    test('rejects out-of-range, missing and unexpected values', () {
      final g = CommandGate(() => cmds);
      expect(g.check('SET_BRIGHTNESS', value: 101), isNotNull);
      expect(g.check('SET_BRIGHTNESS', value: 4), isNotNull);
      expect(g.check('SET_BRIGHTNESS'), isNotNull);
      expect(g.check('IDENTIFY', value: 1), isNotNull);
      expect(g.lastRejection, isNotNull);
    });

    test('rejects commands the manifest does not declare (device→phone ones included)', () {
      final g = CommandGate(() => cmds);
      expect(g.check('FORMAT_FLASH'), isNotNull);
      expect(g.check(OrbitCommand.playPause.wire), isNotNull);
    });

    test('rejects everything while the manifest is not loaded', () {
      final g = CommandGate(() => null);
      expect(g.check('PING'), isNotNull);
    });

    test('every phone→device command the module UI sends is declared with the firmware ranges', () {
      final g = CommandGate(() => cmds);
      // Ranges from hardware/firmware/orbitdrive-firmware/lib/orbit_protocol/src/orbit_protocol.cpp
      expect(g.check('SHOW_SCREEN', value: 6), isNull, reason: 'Trip screen is index 6');
      expect(g.check('TIMER_START', value: 900), isNull);
      expect(g.check('TIMER_START', value: 35999), isNull);
      expect(g.check('TIMER_START', value: 0), isNotNull);
      expect(g.check('TIMER_CANCEL'), isNull);
    });
  });

  group('send paths honour the gate', () {
    test('OrbitSync.command does not write a rejected command', () async {
      final t = FakeBleTransport();
      final link = BleManager(t, isAndroid: true);
      final sync = OrbitSync(
        ble: link,
        gps: GpsService(),
        weather: WeatherService(),
        media: MediaService(),
        notifications: NotificationService(),
        time: TimeService(),
      )..gate = CommandGate(() => cmds);
      link.connect('id', 'OrbitDrive');
      await Future<void>.delayed(_tick);
      await Future<void>.delayed(_tick);
      expect(link.ready, isTrue);
      final before = t.writes.length;
      expect(await sync.command(OrbitCommand.setBrightness, value: 500), isFalse);
      expect(t.writes.length, before);
      expect(await sync.command(OrbitCommand.setBrightness, value: 50), isTrue);
      expect(t.writes.length, greaterThan(before));
      sync.stop();
      await link.disconnect();
      link.dispose();
    });

    test('LanClient.command rejects invalid commands before any network call', () async {
      final lan = LanClient(storage: MemorySecureStore(), gate: CommandGate(() => cmds));
      expect(await lan.command('SET_THEME', value: 9), isFalse);
      expect(lan.error, contains('at most'));
    });
  });
}
