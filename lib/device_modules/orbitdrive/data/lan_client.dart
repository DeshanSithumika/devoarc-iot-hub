import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/secure_store.dart';
import 'command_gate.dart';

/// Crypto helpers shared with the firmware (src/connectivity/lan_server.*). Must match byte for byte.
class LanCrypto {
  static const iterations = 25000;

  static String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  static Uint8List unhex(String s) =>
      Uint8List.fromList([for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);
  static Uint8List randomBytes(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }

  static Uint8List hmac(List<int> key, String msg) => Uint8List.fromList(Hmac(sha256, key).convert(utf8.encode(msg)).bytes);

  /// PBKDF2-HMAC-SHA256, 32-byte output (RFC 8018). Runs in a background isolate via [deriveKey].
  static Uint8List pbkdf2(String password, List<int> salt, int iterations) {
    final mac = Hmac(sha256, utf8.encode(password));
    final block = Uint8List.fromList([...salt, 0, 0, 0, 1]);
    var u = mac.convert(block).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = mac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  static Future<Uint8List> deriveKey(String password, List<int> salt, int iterations) =>
      compute(_pbkdf2Isolate, [password, Uint8List.fromList(salt), iterations]);
  static Uint8List _pbkdf2Isolate(List<Object> a) => pbkdf2(a[0] as String, a[1] as List<int>, a[2] as int);
}

class LanException implements Exception {
  final String code, message;
  const LanException(this.code, this.message);
  @override
  String toString() => message;
}

/// Remembered remote credentials: the derived key only (never the password), in the platform keystore.
class LanCredential {
  final String host, saltHex, keyHex;
  final int iter;
  const LanCredential(this.host, this.saltHex, this.iter, this.keyHex);
  Map<String, Object> toJson() => {'host': host, 'salt': saltHex, 'iter': iter, 'key': keyHex};
  static LanCredential? fromJson(String? s) {
    if (s == null) return null;
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return LanCredential(m['host'] as String, m['salt'] as String, (m['iter'] as num).toInt(), m['key'] as String);
    } catch (_) {
      return null;
    }
  }
}

/// Wi-Fi (LAN) remote control client: challenge-response login, HMAC-signed requests with a replay counter,
/// verified responses. Spec: docs/23_WIFI_LAN_CONTROL.md.
class LanClient extends ChangeNotifier {
  LanClient({http.Client? client, required this._storage, this.gate}) : _http = client ?? http.Client();
  final http.Client _http;
  final SecureStore _storage;
  final CommandGate? gate;
  static const credKey = 'orbitdrive.lan_credential';
  static const hostKey = 'orbitdrive.lan_host';

  String? host;
  String? _sid;
  Uint8List? _sk;
  int _ctr = 0;
  bool busy = false;
  String? error;
  Map<String, dynamic> status = {};
  DateTime? lastUpdate;
  Timer? _poll;
  bool get loggedIn => _sid != null;

  Future<void> loadHost() async {
    host ??= (await SharedPreferences.getInstance()).getString(hostKey);
    notifyListeners();
  }

  Future<void> rememberHost(String h) async {
    host = h;
    await (await SharedPreferences.getInstance()).setString(hostKey, h);
  }

  Future<LanCredential?> savedCredential() async {
    try {
      return LanCredential.fromJson(await _storage.read(credKey));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCredential(LanCredential c) async {
    try {
      await _storage.write(credKey, jsonEncode(c.toJson()));
    } catch (_) {
      /* keystore unavailable: user types the password next time */
    }
  }

  Future<void> forgetCredential() async {
    try {
      await _storage.delete(credKey);
    } catch (_) {}
  }

  Uri _uri(String path) => Uri.parse('http://${host!}$path');

  Future<Map<String, dynamic>> info(String h) async {
    final r = await _http.get(Uri.parse('http://$h/api/info')).timeout(const Duration(seconds: 5));
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  /// Logs in with the password (derives the key) or with a remembered key.
  Future<bool> login(String h, {String? password, LanCredential? saved, bool remember = true}) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      host = h.trim();
      final begin = await _http
          .post(_uri('/api/login/begin'), headers: {'Content-Type': 'application/json'}, body: '{}')
          .timeout(const Duration(seconds: 6));
      final b = _decode(begin.body);
      if (begin.statusCode == 429) throw LanException('LOCKED', 'Too many wrong passwords. Try again in ${b['retry_s'] ?? 60} s.');
      if (begin.statusCode == 403) {
        throw const LanException(
          'REMOTE_DISABLED',
          'Remote control is not set up on this OrbitDrive. Set a remote password from the Device tab while connected over Bluetooth.',
        );
      }
      if (begin.statusCode != 200) throw LanException('HTTP', 'Device answered ${begin.statusCode}');
      final saltHex = b['salt'] as String, iter = (b['iter'] as num).toInt(), snonce = b['snonce'] as String;
      Uint8List key;
      if (saved != null && saved.saltHex == saltHex && saved.iter == iter) {
        key = LanCrypto.unhex(saved.keyHex);
      } else if (password != null && password.isNotEmpty) {
        key = await LanCrypto.deriveKey(password, LanCrypto.unhex(saltHex), iter);
      } else {
        throw const LanException('PASSWORD', 'Enter the remote password.');
      }
      final cnonce = LanCrypto.hex(LanCrypto.randomBytes(16));
      final tail = '|$snonce|$cnonce';
      final proof = LanCrypto.hex(LanCrypto.hmac(key, 'orbit-login$tail'));
      final fin = await _http
          .post(
            _uri('/api/login/finish'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'cnonce': cnonce, 'proof': proof}),
          )
          .timeout(const Duration(seconds: 6));
      final f = _decode(fin.body);
      if (fin.statusCode == 401) {
        if (saved != null) await forgetCredential();
        throw const LanException('WRONG_PASSWORD', 'Wrong password.');
      }
      if (fin.statusCode == 429) throw const LanException('LOCKED', 'Too many wrong passwords. Wait a minute and try again.');
      if (fin.statusCode != 200) throw LanException('HTTP', 'Device answered ${fin.statusCode}');
      // mutual authentication: the device must also know the key
      if (f['server_proof'] != LanCrypto.hex(LanCrypto.hmac(key, 'orbit-server$tail'))) {
        throw const LanException('IMPOSTOR', 'The device at this address could not prove it is your OrbitDrive.');
      }
      _sid = f['sid'] as String;
      _sk = LanCrypto.hmac(key, 'orbit-session$tail');
      _ctr = 0;
      await rememberHost(host!);
      if (remember) await saveCredential(LanCredential(host!, saltHex, iter, LanCrypto.hex(key)));
      await refresh();
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
      return true;
    } on LanException catch (e) {
      error = e.message;
      return false;
    } on TimeoutException {
      error = 'No answer from $h. Check that the OrbitDrive is on the same Wi-Fi and set to "Always on".';
      return false;
    } catch (e) {
      error = 'Could not reach $h ($e)';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Map<String, dynamic> _decode(String body) {
    try {
      final d = jsonDecode(body);
      return d is Map<String, dynamic> ? d : {};
    } catch (_) {
      return {};
    }
  }

  /// Signed request. Returns the verified JSON body; throws [LanException].
  Future<Map<String, dynamic>> request(String method, String path, [Map<String, Object?>? body]) async {
    if (_sid == null || _sk == null || host == null) throw const LanException('LOGIN_REQUIRED', 'Not logged in');
    final b = body == null ? '' : jsonEncode(body);
    final ctr = ++_ctr;
    final sig = LanCrypto.hex(LanCrypto.hmac(_sk!, '$method\n$path\n$ctr\n$b'));
    final headers = {'X-Orbit-Sid': _sid!, 'X-Orbit-Ctr': '$ctr', 'X-Orbit-Sig': sig, 'Content-Type': 'application/json'};
    final r = method == 'GET'
        ? await _http.get(_uri(path), headers: headers).timeout(const Duration(seconds: 6))
        : await _http.post(_uri(path), headers: headers, body: b).timeout(const Duration(seconds: 6));
    if (r.statusCode == 401) {
      _dropSession();
      throw const LanException('LOGIN_REQUIRED', 'Session ended. Log in again.');
    }
    final expect = LanCrypto.hex(LanCrypto.hmac(_sk!, 'resp\n$ctr\n${r.body}'));
    if (r.headers['x-orbit-sig'] != expect) {
      throw const LanException('BAD_SIGNATURE', 'Reply failed verification (not from your OrbitDrive).');
    }
    final m = _decode(r.body);
    if (r.statusCode != 200) throw LanException('${m['error'] ?? r.statusCode}', 'Device refused: ${m['error'] ?? r.statusCode}');
    return m;
  }

  Future<void> refresh() async {
    if (!loggedIn) return;
    try {
      status = await request('GET', '/api/status');
      lastUpdate = DateTime.now();
      error = null;
    } on LanException catch (e) {
      error = e.message;
    } catch (e) {
      error = 'Connection lost ($e)';
    }
    notifyListeners();
  }

  Future<bool> send(String path, Map<String, Object?> body) async {
    try {
      await request('POST', path, body);
      unawaited(Future.delayed(const Duration(milliseconds: 400), refresh));
      return true;
    } on LanException catch (e) {
      error = e.message;
    } catch (e) {
      error = '$e';
    }
    notifyListeners();
    return false;
  }

  /// Rejected without sending when the manifest does not declare the command or the value is out of range.
  Future<bool> command(String cmd, {int? value}) async {
    final rejected = gate?.check(cmd, value: value);
    if (rejected != null) {
      error = rejected;
      notifyListeners();
      return false;
    }
    return send('/api/cmd', {'v': 1, 't': 'cmd', 'seq': _ctr, 'cmd': cmd, 'val': ?value});
  }

  Future<bool> config(Map<String, Object?> cfg) => send('/api/config', {'v': 1, 't': 'cfg', ...cfg});
  Future<bool> message(String text, {int seconds = 15}) => send('/api/msg', {'v': 1, 't': 'msg', 'text': text, 'secs': seconds});

  void _dropSession() {
    _poll?.cancel();
    _sid = null;
    _sk = null;
    notifyListeners();
  }

  /// Forgets the remembered host and key (device removed from the hub).
  Future<void> forgetAll() async {
    await logout();
    host = null;
    await forgetCredential();
    await (await SharedPreferences.getInstance()).remove(hostKey);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      if (loggedIn) await request('POST', '/api/logout');
    } catch (_) {}
    _dropSession();
    status = {};
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }
}
