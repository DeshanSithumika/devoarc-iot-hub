import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/notification_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/native_bridge.dart';

/// Notification forwarding policy + live summary. Defaults protect privacy: forwarding OFF, preview OFF.
/// The Android listener never forwards OTP-like text or secret/private notifications, and stores nothing.
class NotificationService extends ChangeNotifier {
  StreamSubscription<dynamic>? _sub;
  NotificationData current = const NotificationData();
  bool enabled = false, preview = false, allowListMode = false;
  Set<String> allowed = {};
  DateTime? lastEvent; // last summary received from the Android listener

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    enabled = p.getBool('orbitdrive.notif_enabled') ?? false;
    preview = p.getBool('orbitdrive.notif_preview') ?? false;
    allowListMode = p.getBool('orbitdrive.notif_allowlist') ?? false;
    allowed = (p.getStringList('orbitdrive.notif_allowed') ?? const []).toSet();
    await _push();
  }

  void start() {
    if (!NativeBridge.supported || _sub != null) return;
    _sub = NativeBridge.notifications.receiveBroadcastStream().listen((e) {
      lastEvent = DateTime.now();
      final n = NotificationData.fromMap(e as Map);
      if (n != current) current = n;
      notifyListeners();
    }, onError: (Object _) {});
  }

  Future<void> update({bool? enabled, bool? preview, bool? allowListMode, Set<String>? allowed}) async {
    this.enabled = enabled ?? this.enabled;
    this.preview = (preview ?? this.preview) && this.enabled;
    this.allowListMode = allowListMode ?? this.allowListMode;
    this.allowed = allowed ?? this.allowed;
    final p = await SharedPreferences.getInstance();
    await p.setBool('orbitdrive.notif_enabled', this.enabled);
    await p.setBool('orbitdrive.notif_preview', this.preview);
    await p.setBool('orbitdrive.notif_allowlist', this.allowListMode);
    await p.setStringList('orbitdrive.notif_allowed', this.allowed.toList());
    await _push();
    notifyListeners();
  }

  /// Re-sends the policy so the listener publishes a fresh summary (e.g. after it was re-bound).
  Future<void> resync() => _push();

  Future<void> _push() =>
      NativeBridge.setNotificationPolicy(enabled: enabled, preview: preview, allowListMode: allowListMode, allowed: allowed.toList());

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
