import 'package:flutter/foundation.dart';

/// Safe logging: debug builds only, and values that look like secrets are redacted before they
/// reach the console. Never pass raw tokens, passwords or keys to this logger anyway.
abstract final class Log {
  static final _secretPatterns = <RegExp>[
    RegExp(r'(authorization|bearer|token|password|pass|secret|key|psk)("?\s*[:=]\s*"?)([^",\s}]+)', caseSensitive: false),
    RegExp(r'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]+'), // JWT
  ];

  static String redact(String message) {
    var out = message;
    out = out.replaceAllMapped(_secretPatterns[0], (m) => '${m[1]}${m[2]}***');
    out = out.replaceAll(_secretPatterns[1], '***jwt***');
    return out;
  }

  static void d(String tag, String message) {
    if (kReleaseMode) return;
    debugPrint('[$tag] ${redact(message)}');
  }

  static void e(String tag, String message, [Object? error, StackTrace? st]) {
    if (kReleaseMode) return;
    debugPrint('[$tag] ERROR ${redact(message)}${error != null ? ': ${redact('$error')}' : ''}');
    if (st != null) debugPrint('$st');
  }
}
