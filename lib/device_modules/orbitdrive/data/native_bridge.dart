import 'dart:io';

import 'package:flutter/services.dart';

/// Android-only platform channels (see android/app/src/main/kotlin/lk/devoarc/orbitdrive/). On iOS these
/// features do not exist (docs/11_IOS_INTEGRATION.md); calls return safe defaults.
class NativeBridge {
  static const _m = MethodChannel('lk.devoarc.orbitdrive/native');
  static const media = EventChannel('lk.devoarc.orbitdrive/media');
  static const notifications = EventChannel('lk.devoarc.orbitdrive/notifications');
  static bool get supported => Platform.isAndroid;

  static Future<T?> _call<T>(String method, [Object? args]) async {
    if (!supported) return null;
    try {
      return await _m.invokeMethod<T>(method, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static int? _sdk;

  /// Android API level (0 on iOS).
  static Future<int> sdkInt() async => _sdk ??= (await _call<int>('sdkInt')) ?? 0;

  static Future<bool> isNotificationAccessGranted() async => (await _call<bool>('isNotificationAccessGranted')) ?? false;
  static Future<bool> isListenerConnected() async => (await _call<bool>('isListenerConnected')) ?? false;
  static Future<void> openNotificationAccessSettings() => _call('openNotificationAccessSettings');
  static Future<void> openAppSettings() => _call('openAppSettings');
  static Future<void> requestListenerRebind() => _call('requestListenerRebind');
  static Future<void> setNotificationPolicy({
    required bool enabled,
    required bool preview,
    required bool allowListMode,
    required List<String> allowed,
  }) => _call('setNotificationPolicy', {'enabled': enabled, 'preview': preview, 'allowListMode': allowListMode, 'allowed': allowed});
  static Future<List<Map<String, String>>> seenApps() async {
    if (!supported) return const [];
    try {
      final r = await _m.invokeListMethod<Map<dynamic, dynamic>>('seenApps') ?? const [];
      return r.map((e) => {'package': '${e['package']}', 'label': '${e['label']}'}).toList()
        ..sort((a, b) => a['label']!.toLowerCase().compareTo(b['label']!.toLowerCase()));
    } on PlatformException {
      return const [];
    }
  }

  /// cmd: play_pause | next | previous. Returns false when no media session is controllable.
  static Future<bool> mediaCommand(String cmd) async => (await _call<bool>('mediaCommand', {'cmd': cmd})) ?? false;
}
