import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/domain/pairing_info.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/data/setup_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pairing URI round-trips, including special characters', () {
    const info = PairingInfo(id: '7F3A', ssid: 'DevoArc-BodyCam-7F3A', password: 'p@ss;w:rd&=?', token: 'tok_-123');
    final parsed = PairingInfo.tryParse(info.toUri())!;
    expect(parsed.ssid, info.ssid);
    expect(parsed.password, info.password);
    expect(parsed.token, info.token);
    expect(parsed.id, '7F3A');
  });

  test('rejects other QR codes', () {
    expect(PairingInfo.tryParse('WIFI:T:WPA;S:x;P:12345678;;'), isNull);
    expect(PairingInfo.tryParse('https://example.com'), isNull);
    expect(PairingInfo.tryParse('devoarc-bodycam://pair?s=x&p=short&t=t'), isNull);
  });

  test('Wi-Fi QR escapes reserved characters', () {
    const info = PairingInfo(id: '1', ssid: 'a;b', password: r'p:w\d,"x', token: 't');
    expect(info.toWifiQr(), r'WIFI:T:WPA;S:a\;b;P:p\:w\\d\,\"x;;');
  });

  test('setup command decrypts with SHA-256(token) and nonce|ct|tag layout', () async {
    const token = 'device-token';
    final payload = await encryptCommand(token, {'cmd': 'join', 'ssid': 'Home', 'pass': 'secret123'});
    final nonce = payload.sublist(0, 12);
    final mac = payload.sublist(payload.length - 16);
    final ct = payload.sublist(12, payload.length - 16);
    final key = SecretKey((await Sha256().hash(utf8.encode(token))).bytes);
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(ct, nonce: nonce, mac: Mac(mac)),
      secretKey: key,
    );
    expect(jsonDecode(utf8.decode(clear)), {'cmd': 'join', 'ssid': 'Home', 'pass': 'secret123'});
  });
}
