// BleManager lifecycle against a FAKE transport (software simulation, no Bluetooth hardware).
import 'dart:convert';

import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ble_transport.dart';

const _tick = Duration(milliseconds: 30);

void main() {
  test('every LinkPhase maps to a hub LinkStatus', () {
    expect(linkStatusFor(LinkPhase.idle), LinkStatus.disconnected);
    expect(linkStatusFor(LinkPhase.connecting), LinkStatus.connecting);
    expect(linkStatusFor(LinkPhase.pairing), LinkStatus.pairing);
    expect(linkStatusFor(LinkPhase.ready), LinkStatus.connected);
    expect(linkStatusFor(LinkPhase.reconnecting), LinkStatus.reconnecting);
    expect(linkStatusFor(LinkPhase.failed), LinkStatus.failed);
    expect(LinkPhase.values.map(linkStatusFor).where((s) => s.isUsable), [LinkStatus.connected]);
  });

  test('connect waits for pairing (encrypted read retries) then becomes ready', () async {
    final t = FakeBleTransport(pairingFailures: 2);
    final m = BleManager(t, isAndroid: true);
    var readyCalls = 0;
    m.onReady = () => readyCalls++;
    m.connect('AA:BB', 'OrbitDrive-1A2B');
    await Future<void>.delayed(_tick);
    expect(m.phase, LinkPhase.pairing);
    await Future<void>.delayed(BleManager.pairingRetryDelay + _tick);
    await Future<void>.delayed(BleManager.pairingRetryDelay + _tick);
    await Future<void>.delayed(_tick);
    expect(m.phase, LinkPhase.ready);
    expect(m.ready, isTrue);
    expect(m.mtu, 247);
    expect(m.fwInfo['fw'], '1.2.3');
    expect(m.deviceConfig['brightness'], 80);
    expect(readyCalls, 1);
    await m.disconnect();
    m.dispose();
  });

  test('sendMessage is refused while not connected (never appears successful)', () async {
    final t = FakeBleTransport();
    final m = BleManager(t, isAndroid: true);
    expect(await m.sendMessage(buildPing(1)), isFalse);
    expect(await m.writeConfig({'v': 1, 't': 'cfg'}), isFalse);
    expect(t.writes, isEmpty);
    m.dispose();
  });

  test('frames are written in order to RX within MTU-3 bytes', () async {
    final t = FakeBleTransport();
    final m = BleManager(t, isAndroid: false); // iOS path: MTU 185
    m.connect('id', 'OrbitDrive');
    await Future<void>.delayed(_tick);
    await Future<void>.delayed(_tick);
    expect(m.ready, isTrue);
    final msg = jsonEncode({'v': 1, 't': 'msg', 'text': 'x' * 400});
    expect(await m.sendMessage(msg, withResponse: true), isTrue);
    final rx = t.writes.where((w) => w.$1 == OrbitUuids.rx).toList();
    expect(rx.length, greaterThan(1));
    for (final w in rx) {
      expect(w.$2.length, lessThanOrEqualTo(185 - 3));
      expect(w.$3, isTrue);
    }
    final a = FrameAssembler();
    String? out;
    for (final w in rx) {
      out = a.feed(w.$2) ?? out;
    }
    expect(out, msg);
    await m.disconnect();
    m.dispose();
  });

  test('link loss reconnects with backoff; user disconnect stops reconnecting', () async {
    final t = FakeBleTransport();
    final m = BleManager(t, isAndroid: true);
    m.connect('id', 'OrbitDrive');
    await Future<void>.delayed(_tick);
    await Future<void>.delayed(_tick);
    expect(m.phase, LinkPhase.ready);

    t.dropLink();
    await Future<void>.delayed(_tick);
    expect(m.phase, LinkPhase.reconnecting);
    expect(t.connectCalls.length, 1);
    await Future<void>.delayed(const Duration(seconds: 2) + _tick); // first backoff step
    await Future<void>.delayed(_tick);
    await Future<void>.delayed(_tick);
    expect(t.connectCalls.length, 2);
    expect(m.phase, LinkPhase.ready);

    await m.disconnect();
    expect(m.phase, LinkPhase.idle);
    t.dropLink();
    await Future<void>.delayed(const Duration(seconds: 3)); // longer than the 2 s backoff
    expect(t.connectCalls.length, 2, reason: 'no reconnect after a user disconnect');
    m.dispose();
  });

  test('connect failure schedules a retry instead of reporting ready', () async {
    final t = FakeBleTransport(connectError: Exception('timeout'));
    final m = BleManager(t, isAndroid: true);
    m.connect('id', 'OrbitDrive');
    await Future<void>.delayed(_tick);
    expect(m.phase, LinkPhase.reconnecting);
    expect(m.ready, isFalse);
    expect(m.lastError, isNotNull);
    await m.disconnect();
    m.dispose();
  });

  test('device→phone frames are reassembled and dispatched', () async {
    final t = FakeBleTransport();
    final m = BleManager(t, isAndroid: true);
    DeviceMessage? got;
    m.onDeviceMessage = (d) => got = d;
    m.connect('id', 'OrbitDrive');
    await Future<void>.delayed(_tick);
    await Future<void>.delayed(_tick);
    for (final f in encodeFrames('{"v":1,"t":"cmd","seq":7,"cmd":"PLAY_PAUSE"}', 3, 20)) {
      t.notifyTx(f);
    }
    await Future<void>.delayed(_tick);
    expect(got?.command, OrbitCommand.playPause);
    expect(m.rxMessages, 1);
    await m.disconnect();
    m.dispose();
  });
}
