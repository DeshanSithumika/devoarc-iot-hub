import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';

void main() {
  group('framing (same rules as firmware lib/orbit_protocol)', () {
    test('single frame has FIRST|LAST flags and the sequence byte', () {
      final f = encodeFrames('{"v":1,"t":"ping"}', 7, 244);
      expect(f.length, 1);
      expect(f[0][0], 7);
      expect(f[0][1], kFlagFirst | kFlagLast);
    });
    test('round trip at default MTU 23 (20-byte frames) with multi-byte UTF-8', () {
      final msg = jsonEncode({
        'v': 1,
        't': 'dash',
        'media': {'title': 'සිංහල ගීතය ' * 10, 'artist': 'x'},
      });
      final frames = encodeFrames(msg, 200, 20);
      expect(frames.length, greaterThan(10));
      for (var i = 0; i < frames.length; i++) {
        expect(frames[i][1] >> 2, i);
        expect(frames[i].length, lessThanOrEqualTo(20));
      }
      final a = FrameAssembler();
      String? out;
      for (final f in frames) {
        out = a.feed(f);
      }
      expect(out, msg);
    });
    test('out-of-order frame is rejected', () {
      final frames = encodeFrames('x' * 100, 3, 20);
      final a = FrameAssembler();
      a.feed(frames[0]);
      expect(a.feed(frames[2]), isNull);
      expect(a.errors, 1);
    });
    test('message over 1024 bytes cannot be framed', () {
      expect(() => encodeFrames('x' * 1025, 0, 244), throwsArgumentError);
    });
  });

  group('builders produce exactly what the firmware validates', () {
    test('command JSON', () {
      expect(buildCommand(5, OrbitCommand.setBrightness, value: 60), '{"v":1,"t":"cmd","seq":5,"cmd":"SET_BRIGHTNESS","val":60}');
    });
    test('dashboard fields are clamped and truncated to device limits', () {
      final b = DashBuilder(1)
        ..speed(250, accuracyM: 3, ageS: 0.5)
        ..weather(tempC: 200, cond: 'tornado', text: 'A very long weather description', ts: 1795000000)
        ..media(title: 'T' * 200, artist: 'A', playing: true)
        ..notifications(count: 5000, cat: 'x', app: 'Messages', call: false);
      final m = jsonDecode(b.build()) as Map<String, dynamic>;
      expect(m['speed']['mps'], 100);
      expect(m['weather']['temp'], 70);
      expect(m['weather']['cond'], 'unknown');
      expect(utf8.encode(m['weather']['text'] as String).length, lessThanOrEqualTo(Limits.cond));
      expect((m['media']['title'] as String).length, Limits.title);
      expect(m['notif']['count'], 999);
      expect(m['notif']['cat'], 'other');
    });
    test('no-fix speed is an explicit null', () {
      final b = DashBuilder(2)..speed(null);
      expect(jsonDecode(b.build())['speed'], {'mps': null});
    });
    test('UTF-8 truncation never splits a character', () {
      expect(truncateUtf8('abéé', 5), 'abé');
    });
  });

  group('device messages', () {
    test('command, ack, error', () {
      final c = DeviceMessage.parse('{"v":1,"t":"cmd","seq":9,"cmd":"PLAY_PAUSE"}');
      expect(c.type, DeviceMessageType.command);
      expect(c.command, OrbitCommand.playPause);
      expect(DeviceMessage.parse('{"v":1,"t":"ack","seq":3}').type, DeviceMessageType.ack);
      final e = DeviceMessage.parse('{"v":1,"t":"err","seq":3,"code":"BAD_FIELD"}');
      expect(e.errorCode, 'BAD_FIELD');
    });
    test('wrong version / garbage -> unknown', () {
      expect(DeviceMessage.parse('{"v":2,"t":"cmd"}').type, DeviceMessageType.unknown);
      expect(DeviceMessage.parse('nope').type, DeviceMessageType.unknown);
    });
  });
}
