import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Key/value store for secrets (auth tokens, device API tokens, device Wi-Fi passwords).
/// Backed by Keychain (iOS) and EncryptedSharedPreferences/Keystore (Android). Secrets must never
/// go to SharedPreferences or the SQLite database.
abstract interface class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<void> deleteWhere(bool Function(String key) test);
}

class PlatformSecureStore implements SecureStore {
  PlatformSecureStore([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device));
  final FlutterSecureStorage _s;

  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
  @override
  Future<void> deleteWhere(bool Function(String key) test) async {
    final all = await _s.readAll();
    for (final k in all.keys.where(test)) {
      await _s.delete(key: k);
    }
  }
}

/// In-memory implementation for tests.
class MemorySecureStore implements SecureStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<void> deleteWhere(bool Function(String key) test) async => values.removeWhere((k, _) => test(k));
}

final secureStoreProvider = Provider<SecureStore>((ref) => PlatformSecureStore());

/// Namespaced secret keys for one registered device.
abstract final class DeviceSecrets {
  static String key(String deviceId, String name) => 'device.$deviceId.$name';
  static bool belongsTo(String key, String deviceId) => key.startsWith('device.$deviceId.');
}
