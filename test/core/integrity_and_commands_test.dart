import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:devoarc_iot_hub/core/device/command_spec.dart';
import 'package:devoarc_iot_hub/core/logging/log.dart';
import 'package:devoarc_iot_hub/core/security/integrity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Integrity', () {
    test('canonical JSON is independent of key order', () {
      final a = {
        'b': 1,
        'a': {
          'y': [
            3,
            {'z': 1, 'x': 2},
          ],
          'x': true,
        },
      };
      final b = {
        'a': {
          'x': true,
          'y': [
            3,
            {'x': 2, 'z': 1},
          ],
        },
        'b': 1,
      };
      expect(Integrity.canonicalJson(a), Integrity.canonicalJson(b));
      expect(Integrity.canonicalJson(a), '{"a":{"x":true,"y":[3,{"x":2,"z":1}]},"b":1}');
    });

    test('checksum ignores the checksum field and detects any change', () {
      final m = <String, Object?>{'moduleId': 'x', 'version': '1.0.0'};
      final c = Integrity.jsonChecksum(m);
      expect(c, startsWith('sha256:'));
      expect(Integrity.jsonChecksum({...m, 'checksum': 'anything'}), c);
      expect(Integrity.jsonChecksum({...m, 'version': '1.0.1'}), isNot(c));
    });

    test('constant-time equality', () {
      expect(Integrity.constantTimeEquals('abc', 'abc'), isTrue);
      expect(Integrity.constantTimeEquals('abc', 'abd'), isFalse);
      expect(Integrity.constantTimeEquals('abc', 'ab'), isFalse);
    });

    test('Ed25519 verification accepts a valid signature and rejects tampering or bad input', () async {
      final algo = Ed25519();
      final kp = await algo.newKeyPair();
      final pk = base64Encode((await kp.extractPublicKey()).bytes);
      final msg = utf8.encode('{"moduleId":"x"}');
      final sig = base64Encode((await algo.sign(msg, keyPair: kp)).bytes);
      expect(await Integrity.verifyEd25519(message: msg, signatureB64: sig, publicKeyB64: pk), isTrue);
      expect(await Integrity.verifyEd25519(message: utf8.encode('{"moduleId":"y"}'), signatureB64: sig, publicKeyB64: pk), isFalse);
      expect(await Integrity.verifyEd25519(message: msg, signatureB64: 'not base64!', publicKeyB64: pk), isFalse);
    });
  });

  group('Safe logging', () {
    test('redacts tokens, passwords and JWTs', () {
      final out = Log.redact('login token=abc123 "pass":"hunter2" Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTYifQ.sig');
      expect(out, isNot(contains('abc123')));
      expect(out, isNot(contains('hunter2')));
      expect(out, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    });
  });

  group('Command validation', () {
    final v = CommandValidator([
      CommandSpec.fromJson({
        'name': 'SET_BRIGHTNESS',
        'params': [
          {'name': 'val', 'type': 'integer', 'min': 5, 'max': 100},
        ],
      }),
      CommandSpec.fromJson({'name': 'PING'}),
      CommandSpec.fromJson({
        'name': 'SET_UNIT',
        'params': [
          {
            'name': 'unit',
            'type': 'string',
            'allowed': ['kmh', 'mph'],
          },
        ],
      }),
    ]);

    test('accepts valid commands', () {
      expect(v.validate('SET_BRIGHTNESS', {'val': 60}), isNull);
      expect(v.validate('PING', {}), isNull);
      expect(v.validate('SET_UNIT', {'unit': 'mph'}), isNull);
    });

    test('rejects unknown commands, missing, extra, out-of-range and wrong-type values', () {
      expect(v.validate('SELF_DESTRUCT', {}), contains('not supported'));
      expect(v.validate('SET_BRIGHTNESS', {}), contains('required'));
      expect(v.validate('SET_BRIGHTNESS', {'val': 4}), contains('at least'));
      expect(v.validate('SET_BRIGHTNESS', {'val': 101}), contains('at most'));
      expect(v.validate('SET_BRIGHTNESS', {'val': 50.5}), contains('whole number'));
      expect(v.validate('PING', {'x': 1}), contains('Unknown parameter'));
      expect(v.validate('SET_UNIT', {'unit': 'knots'}), contains('one of'));
    });

    test('spec round-trips through JSON', () {
      final spec = CommandSpec.fromJson({
        'name': 'SHOW_SCREEN',
        'params': [
          {'name': 'val', 'type': 'integer', 'min': 0, 'max': 5},
        ],
      });
      expect(CommandSpec.fromJson(spec.toJson()).validate({'val': 6}), isNotNull);
    });
  });
}
