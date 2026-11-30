import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_store.dart';

class AuthTokens {
  const AuthTokens({required this.accessToken, required this.refreshToken, required this.expiresAt});
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool get expired => DateTime.now().isAfter(expiresAt.subtract(const Duration(seconds: 30)));
}

/// Auth tokens in secure storage only.
class TokenStore {
  TokenStore(this._store);
  final SecureStore _store;

  static const _access = 'auth.access', _refresh = 'auth.refresh', _exp = 'auth.expiresAt';

  Future<AuthTokens?> read() async {
    final a = await _store.read(_access), r = await _store.read(_refresh), e = await _store.read(_exp);
    if (a == null || r == null || e == null) return null;
    final exp = DateTime.tryParse(e);
    return exp == null ? null : AuthTokens(accessToken: a, refreshToken: r, expiresAt: exp);
  }

  Future<void> save(AuthTokens t) async {
    await _store.write(_access, t.accessToken);
    await _store.write(_refresh, t.refreshToken);
    await _store.write(_exp, t.expiresAt.toUtc().toIso8601String());
  }

  Future<void> clear() async {
    await _store.delete(_access);
    await _store.delete(_refresh);
    await _store.delete(_exp);
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore(ref.watch(secureStoreProvider)));
