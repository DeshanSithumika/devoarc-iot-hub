import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';

/// Integrity and authenticity helpers for module manifests and firmware metadata.
abstract final class Integrity {
  /// Deterministic JSON: object keys sorted recursively, no whitespace. Used so the same
  /// manifest always hashes to the same value regardless of key order on the wire.
  static String canonicalJson(Object? value) => jsonEncode(_sort(value));

  static Object? _sort(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => '$k').toList()..sort();
      return {for (final k in keys) k: _sort(v[k])};
    }
    if (v is List) return v.map(_sort).toList();
    return v;
  }

  static String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  /// `sha256:<hex>` of the canonical JSON of [json] with the [excludeKey] field removed.
  static String jsonChecksum(Map<String, Object?> json, {String excludeKey = 'checksum'}) {
    final copy = Map<String, Object?>.of(json)..remove(excludeKey);
    return 'sha256:${sha256Hex(utf8.encode(canonicalJson(copy)))}';
  }

  /// Constant-time string comparison (avoids leaking how many leading characters matched).
  static bool constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Verifies an Ed25519 [signatureB64] over [message] with the platform's public key.
  /// Returns false (never throws) for malformed input.
  static Future<bool> verifyEd25519({required List<int> message, required String signatureB64, required String publicKeyB64}) async {
    try {
      final pk = SimplePublicKey(base64Decode(publicKeyB64), type: KeyPairType.ed25519);
      return await Ed25519().verify(message, signature: Signature(base64Decode(signatureB64), publicKey: pk));
    } catch (_) {
      return false;
    }
  }
}
