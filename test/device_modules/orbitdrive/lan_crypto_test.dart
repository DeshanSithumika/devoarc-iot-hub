// LAN login crypto must match the firmware (mbedTLS HMAC-SHA256) byte for byte.
// Expected values computed independently with Python hashlib/hmac.
import 'package:flutter_test/flutter_test.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/lan_client.dart';

void main() {
  test('PBKDF2-HMAC-SHA256 RFC 7914 vector (passwd/salt/1)', () {
    expect(
      LanCrypto.hex(LanCrypto.pbkdf2('passwd', 'salt'.codeUnits, 1)),
      '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc',
    );
  });

  test('login proof, server proof, session key and request signature', () {
    final k = LanCrypto.pbkdf2('orbit-pass-123', LanCrypto.unhex('00112233445566778899aabbccddeeff'), 25000);
    expect(LanCrypto.hex(k), 'b502addfb48aa85495468193118db1eace61a7bc742c575e6806154ba392611b');
    final tail = '|${'aa' * 16}|${'bb' * 16}';
    expect(LanCrypto.hex(LanCrypto.hmac(k, 'orbit-login$tail')), '761a97502a338bff7e7c51fcd6eb4363f8fd55a3928a255282108845b7a629a2');
    expect(LanCrypto.hex(LanCrypto.hmac(k, 'orbit-server$tail')), '9559c3f2afd4dc7d9fe4a3f44a78634c49354727b2fd63ca5f231c603c87122d');
    final sk = LanCrypto.hmac(k, 'orbit-session$tail');
    expect(LanCrypto.hex(sk), 'bdd2732353cb05b22243a1ff0561d311e5176df077b50a9c3791f42fdabec37c');
    expect(LanCrypto.hex(LanCrypto.hmac(sk, 'GET\n/api/status\n1\n')), '5f4887d4ee695ab53d85dbc984638600feedba3b1e1ca3b8a157c8577475a2eb');
  });
}
