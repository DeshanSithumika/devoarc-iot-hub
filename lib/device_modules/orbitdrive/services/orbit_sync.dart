import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/command_gate.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/media_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/notification_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/weather_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/media_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/notification_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/trip_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/device_wifi_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/firmware_update_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/gps_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/time_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/weather_service.dart';

/// Phone -> OrbitDrive synchronisation (1 Hz). Sends only what changed, so BLE traffic stays small:
/// time on connect and every 60 s, speed every tick while GPS runs, weather/media/notifications on change.
/// Handles device -> phone commands (media controls).
class OrbitSync extends ChangeNotifier {
  final BleManager ble;
  final GpsService gps;
  final WeatherService weather;
  final MediaService media;
  final NotificationService notifications;
  final TimeService time;
  DeviceWifiService? wifi;
  CommandGate? gate;
  TripService? trip;
  FirmwareUpdateService? firmware;
  DateTime? _tripSentAt;
  bool _tripSentHasData = false, _overLimit = false;
  OrbitSync({
    required this.ble,
    required this.gps,
    required this.weather,
    required this.media,
    required this.notifications,
    required this.time,
  }) {
    ble.onReady = _onReady;
    ble.onDeviceMessage = _onDeviceMessage;
  }

  Timer? _timer;
  DateTime? _timeSent, _weatherSentAt;
  WeatherData? _weatherSent;
  MediaData? _mediaSent;
  NotificationData? _notifSent;
  DateTime? lastSend;
  String? lastCommand;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  double? _locLat, _locLon;
  int? _locTz;

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _onReady() {
    _timeSent = null;
    _weatherSent = null;
    _mediaSent = null;
    _notifSent = null; // full refresh after (re)connect
    _locLat = null;
    _locTz = null;
    _tripSentAt = null;
    tick();
  }

  /// Gives the device a rounded location + time zone for its own Wi-Fi weather/time, but only when the user has
  /// turned the device's Wi-Fi on (otherwise the device has no use for it). Sent again after moving ~5 km.
  Future<void> _maybeSendLocation() async {
    final w = ble.deviceConfig['wifi'];
    if (w is! Map || (w['mode'] as num? ?? 0) == 0) return;
    final p = gps.lastPosition;
    final tz = DateTime.now().timeZoneOffset.inMinutes;
    if (p == null) return;
    final moved = _locLat == null || (p.latitude - _locLat!).abs() > 0.05 || (p.longitude - _locLon!).abs() > 0.05;
    if (!moved && tz == _locTz) return;
    if (await ble.writeConfig(DeviceSettings.locationCfg(lat: p.latitude, lon: p.longitude, tzMinutes: tz))) {
      _locLat = p.latitude;
      _locLon = p.longitude;
      _locTz = tz;
    }
  }

  Future<void> tick() async {
    // weather follows the GPS position (or the last known one when GPS is off)
    final pos = gps.lastPosition ?? (DateTime.now().second % 30 == 0 ? await _lastKnown() : null);
    if (pos != null) unawaited(weather.maybeRefresh(pos.latitude, pos.longitude));
    if (!ble.ready) return;
    final now = time.now();
    final b = DashBuilder(ble.nextSeq());
    if (_timeSent == null || now.difference(_timeSent!).inSeconds >= 60) {
      b.time(now);
      _timeSent = now;
    }
    if (gps.running) {
      final s = gps.latest;
      if (s == null || s.mps == null || s.ageS > 5) {
        b.speed(null);
      } else {
        b.speed(s.mps, accuracyM: s.accuracyM, ageS: s.ageS);
      }
    }
    final w = weather.current;
    if (w != null && (w != _weatherSent || _weatherSentAt == null || now.difference(_weatherSentAt!).inMinutes >= 5)) {
      b.weather(tempC: w.tempC, cond: w.cond, text: w.text, ts: w.ts);
      _weatherSent = w;
      _weatherSentAt = now;
    }
    if (media.current != _mediaSent) {
      final m = media.current;
      b.media(title: m.title, artist: m.artist, playing: m.playing);
      _mediaSent = m;
    }
    if (notifications.current != _notifSent) {
      final n = notifications.current;
      b.notifications(
        count: n.count,
        cat: n.cat == 'none' ? 'other' : n.cat,
        app: n.app,
        call: n.call,
        caller: n.caller,
        preview: n.preview,
      );
      _notifSent = n;
    }
    final t = trip;
    if (t != null && (t.hasData || _tripSentHasData) && (_tripSentAt == null || now.difference(_tripSentAt!).inSeconds >= 5)) {
      b.trip(active: t.active, distM: t.distM, durS: t.movingS, avgMps: t.avgMps, maxMps: t.maxMps);
      _tripSentAt = now;
      _tripSentHasData = t.hasData;
    }
    _speedAlertHaptic();
    if (now.second % 20 == 0) unawaited(_maybeSendLocation());
    if (!b.hasContent) return;
    if (await ble.sendMessage(b.build())) {
      lastSend = DateTime.now();
      notifyListeners();
    }
  }

  /// The device flashes its ring; the phone vibrates once when crossing the limit (3 km/h hysteresis).
  void _speedAlertHaptic() {
    final lim = (ble.deviceConfig['alert_kmh'] as num?)?.toInt() ?? 0;
    final kmh = gps.latest?.kmh;
    if (lim <= 0 || kmh == null) {
      _overLimit = false;
      return;
    }
    if (!_overLimit && kmh > lim) {
      _overLimit = true;
      HapticFeedback.heavyImpact();
    } else if (_overLimit && kmh < lim - 3) {
      _overLimit = false;
    }
  }

  Future<Position?> _lastKnown() async {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  void _onDeviceMessage(DeviceMessage m) {
    if (m.type == DeviceMessageType.ota) {
      firmware?.onDeviceProgress(m.raw);
      return;
    }
    if (m.type == DeviceMessageType.wifiScan) {
      wifi?.onScanResult(m.raw);
      return;
    }
    if (m.type != DeviceMessageType.command) return;
    switch (m.command) {
      case OrbitCommand.playPause:
        media.playPause();
        break;
      case OrbitCommand.nextTrack:
        media.next();
        break;
      case OrbitCommand.previousTrack:
        media.previous();
        break;
      default:
        return;
    }
    lastCommand = '${m.command!.wire} at ${DateTime.now().toIso8601String().substring(11, 19)}';
    notifyListeners();
  }

  /// Sends one made-up alert so the user can check the device shows notifications. The next tick restores
  /// the real summary (the cached value is cleared).
  Future<bool> sendTestAlert() async {
    if (!ble.ready) return false;
    final b = DashBuilder(ble.nextSeq())
      ..notifications(
        count: (notifications.current.count + 1).clamp(1, 999),
        cat: 'msg',
        app: 'OrbitDrive test',
        call: false,
        preview: notifications.preview ? 'Test alert from DevoArc IoT Hub' : '',
      );
    final ok = await ble.sendMessage(b.build());
    if (ok) {
      lastSend = DateTime.now();
      Timer(const Duration(seconds: 8), () => _notifSent = null); // then send the real state again
      notifyListeners();
    }
    return ok;
  }

  /// Full-screen text message on the device.
  Future<bool> sendText(String text, {int seconds = 15}) =>
      ble.sendMessage(buildTextMessage(ble.nextSeq(), text, seconds: seconds), withResponse: true);

  /// Sends a control command to the device and waits for nothing (ack arrives on TX).
  /// Rejected without sending when the manifest does not declare the command or the value is out of range.
  Future<bool> command(OrbitCommand c, {int? value}) async {
    if (gate?.check(c.wire, value: value) != null) return false;
    return ble.sendMessage(buildCommand(ble.nextSeq(), c, value: value), withResponse: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
