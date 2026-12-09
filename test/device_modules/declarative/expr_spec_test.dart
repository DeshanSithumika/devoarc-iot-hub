import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/device_modules/declarative/spec/expr.dart';
import 'package:devoarc_iot_hub/device_modules/declarative/spec/frame_codec.dart';
import 'package:devoarc_iot_hub/device_modules/declarative/spec/runtime_spec.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> butterflyRuntime() =>
    ((jsonDecode(File('test/fixtures/butterfly_manifest.json').readAsStringSync()) as Map)['runtime']! as Map).cast<String, Object?>();

/// Smallest valid runtime, for validation tests to break one property at a time.
Map<String, Object?> minimal({Map<String, Object?> extra = const {}}) => {
  'kind': 'declarative',
  'specVersion': 1,
  'transport': {'type': 'ble', 'service': '6f1a0001-7b8e-4d3c-9a51-b7e1f1a5b001', 'namePrefix': 'Dev'},
  'state': {
    'on': {'type': 'bool'},
  },
  'screen': [
    {'type': 'toggle', 'bind': 'on', 'label': 'Power'},
  ],
  ...extra,
};

void main() {
  group('expressions', () {
    Object? ev(String s, [Map<String, Object?> v = const {}]) => Expr.parse(s).eval((n) => v[n]);

    test('arithmetic, comparison, logic and precedence', () {
      expect(ev('1 + 2 * 3'), 7);
      expect(ev('(1 + 2) * 3'), 9);
      expect(ev('7 % 4 - -1'), 4);
      expect(ev('10 / 4'), 2.5);
      expect(ev('1 / 0'), 0, reason: 'never throws on bad input');
      expect(ev('a > 2 && !b || c == "x"', {'a': 3, 'b': false}), isTrue);
      expect(ev('a ? "on" : "off"', {'a': 0}), 'off');
      expect(ev('x <= 1 ? "a" : x <= 2 ? "b" : "c"', {'x': 2}), 'b');
    });

    test('text joins and templates', () {
      expect(ev('"Battery " + 42 + "%"'), 'Battery 42%');
      final t = Expr.template('{name}: {fixed(v / 1000, 2)} V {{ok}}');
      expect(t.eval((n) => {'name': 'Pack', 'v': 3712}[n]), 'Pack: 3.71 V {ok}');
      expect(Expr.template('plain').eval((_) => null), 'plain');
    });

    test('functions', () {
      expect(ev('bit(6, 1)'), isTrue);
      expect(ev('bit(6, 0)'), isFalse);
      expect(ev('clamp(150, 0, 100)'), 100);
      expect(ev('round(2.5) + floor(2.9) + abs(-1)'), 6);
      expect(ev('min(3, 4) + max(3, 4)'), 7);
      expect(ev('choose(i, "a", "b")', {'i': 1}), 'b');
      expect(ev('choose(i, "a", "b")', {'i': 5}), isNull);
      expect(ev('has(x)'), isFalse);
      expect(ev('has(x)', {'x': 0}), isTrue);
    });

    test('dotted names and missing values', () {
      expect(ev('link.connected', {'link.connected': true}), isTrue);
      expect(ev('missing + 1'), 1, reason: 'unknown values read as null → 0');
    });

    test('syntax errors are readable', () {
      expect(() => Expr.parse('1 +'), throwsA(isA<ExprException>()));
      expect(() => Expr.parse('a ? b'), throwsA(predicate((e) => '$e'.contains('Expected ":"'))));
      expect(() => Expr.parse('foo(1)'), throwsA(predicate((e) => '$e'.contains('Unknown function foo()'))));
      expect(() => Expr.parse('bit(1)'), throwsA(predicate((e) => '$e'.contains('takes 2'))));
      expect(() => Expr.parse('a # b'), throwsA(isA<ExprException>()));
      expect(() => Expr.template('{a'), throwsA(isA<ExprException>()));
    });

    test('names() lists every variable read', () {
      final s = <String>{};
      Expr.parse('a + f(b) ? c : link.x'.replaceFirst('f(b)', 'abs(b)')).names(s);
      expect(s, {'a', 'b', 'c', 'link.x'});
    });
  });

  group('runtime validation', () {
    void bad(Map<String, Object?> r, String pathPart, String msgPart) => expect(
      () => RuntimeSpec.parse(r),
      throwsA(
        isA<SpecException>().having((e) => e.path, 'path', contains(pathPart)).having((e) => e.message, 'message', contains(msgPart)),
      ),
    );

    test('minimal module parses', () {
      final s = RuntimeSpec.parse(minimal());
      expect(s.state['on']!.initial, false);
      expect(s.icon, 'toys');
    });

    test('newer specVersion asks for an app update', () {
      bad({...minimal(), 'specVersion': 2}, 'specVersion', 'newer version of the app');
    });

    test('typos are caught with the path', () {
      bad(
        {
          ...minimal(),
          'screen': [
            {'type': 'toggle', 'bind': 'on', 'lable': 'x'},
          ],
        },
        'screen[0]',
        'unknown property "lable"',
      );
      bad(
        {
          ...minimal(),
          'screen': [
            {'type': 'dial'},
          ],
        },
        'screen[0].type',
        'unknown widget "dial"',
      );
      bad(
        {
          ...minimal(),
          'screen': [
            {'type': 'text', 'text': '{onn}'},
          ],
        },
        'screen[0].text',
        'unknown name "onn"',
      );
      bad(
        {
          ...minimal(),
          'screen': [
            {'type': 'toggle', 'bind': 'off', 'label': 'x'},
          ],
        },
        'screen[0].bind',
        'unknown state variable "off"',
      );
      bad(
        {
          ...minimal(),
          'screen': [
            {'type': 'slider', 'bind': 'on'},
          ],
        },
        'screen[0].bind',
        'must be number',
      );
      bad(
        {
          ...minimal(),
          'screen': [
            {'type': 'stat', 'value': '1', 'label': 'x', 'icon': 'rocket'},
          ],
        },
        'icon',
        'unknown icon',
      );
      bad(
        {
          ...minimal(),
          'screen': [
            {'type': 'button', 'label': 'x'},
          ],
        },
        'screen[0]',
        '"button" needs "actions"',
      );
      bad(
        {
          ...minimal(),
          'transport': {'type': 'wifi', 'service': 'x', 'namePrefix': 'y'},
        },
        'transport.type',
        'only "ble"',
      );
      bad(
        {
          ...minimal(),
          'transport': {'type': 'ble', 'service': '1234', 'namePrefix': 'y'},
        },
        'transport.service',
        'UUID',
      );
      bad({...minimal(), 'extra': 1}, 'runtime', 'unknown property "extra"');
    });

    test('frames are checked', () {
      const ch = '6f1a0002-7b8e-4d3c-9a51-b7e1f1a5b001';
      bad(
        minimal(
          extra: {
            'outputs': [
              {
                'characteristic': ch,
                'fields': [
                  {'type': 'u8'},
                ],
              },
            ],
          },
        ),
        'fields[0]',
        'exactly one of',
      );
      bad(
        minimal(
          extra: {
            'outputs': [
              {
                'characteristic': ch,
                'fields': [
                  {'type': 'u12', 'const': 1},
                ],
              },
            ],
          },
        ),
        'fields[0].type',
        'must be one of',
      );
      bad(
        minimal(
          extra: {
            'outputs': [
              {
                'characteristic': ch,
                'periodMs': 5,
                'fields': [
                  {'type': 'u8', 'const': 1},
                ],
              },
            ],
          },
        ),
        'periodMs',
        'from 20',
      );
      bad(
        minimal(
          extra: {
            'inputs': [
              {
                'characteristic': ch,
                'fields': [
                  {'name': 'on', 'offset': 0},
                ],
              },
            ],
          },
        ),
        'runtime.inputs',
        'both a state variable and a device field',
      );
    });
  });

  group('butterfly module definition (must match the firmware, bf_phone.h)', () {
    late RuntimeSpec spec;
    setUpAll(() => spec = RuntimeSpec.parse(butterflyRuntime()));

    test('control frame is byte-identical to bf::ControlPacket', () {
      Uint8List enc(Map<String, Object?> v, int seq) => FrameCodec.encode(spec.outputs.single, (n) => v[n], seq);
      expect(enc({'throttle': 1, 'steer': -1, 'pitch': 0.5, 'armed': true, 'glide': true}, 258), [0xB7, 255, 0x81, 64, 0x03, 2]);
      expect(enc({'throttle': 0, 'steer': 0, 'pitch': 0, 'armed': false, 'glide': false}, 0), [0xB7, 0, 0, 0, 0, 0]);
      expect(enc({'throttle': 3, 'steer': 9}, 0).sublist(1, 3), [255, 127], reason: 'clamped to the wire range');
      expect(spec.outputs.single.periodMs, 40);
    });

    test('status frame decodes like bf::PhoneStatus', () {
      final f = Uint8List.fromList([0xB7, 1, 0xA6, 0x0E, 3, 2, 3]); // 3750 mV
      final v = FrameCodec.decode(spec.inputs.single, f)!;
      expect(v['version'], 1);
      expect(v['batteryMv'], 3750);
      expect(v['flightState'], 3);
      expect(v['flightStateLabel'], 'Signal lost: gliding');
      expect(v['sourceLabel'], 'Phone');
      expect(FrameCodec.decode(spec.inputs.single, Uint8List.fromList([0, 1, 0, 0, 0, 0, 0])), isNull, reason: 'wrong magic');
      expect(FrameCodec.decode(spec.inputs.single, Uint8List.fromList([0xB7, 1, 0])), isNull, reason: 'too short');
    });

    test('screen logic: arming needs zero throttle, remote locks controls', () {
      final arm = spec.screen.firstWhere((w) => w.type == 'row').children.first;
      bool enabled(Map<String, Object?> v) => truthy(arm['enabled']!.eval((n) => v[n]));
      expect(enabled({'throttle': 0, 'armed': false, 'source': 0}), isTrue);
      expect(enabled({'throttle': 0.3, 'armed': false, 'source': 2}), isFalse);
      expect(enabled({'throttle': 0.3, 'armed': true, 'source': 2}), isTrue, reason: 'disarming always works');
      expect(enabled({'throttle': 0, 'armed': false, 'source': 1}), isFalse, reason: 'radio remote in control');
      expect(show(arm['label']!.eval((n) => {'throttle': 0.5, 'armed': false}[n])), 'Throttle to 0');
    });
  });
}
