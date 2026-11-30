import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/gps_service.dart';

/// Trip computer from phone GPS: distance, moving time, average (moving) and top speed.
/// Only good fixes count (accuracy <= 25 m), and points closer than the accuracy are ignored so GPS jitter
/// while parked does not add distance. Survives app restarts (saved every 30 s and on pause/stop).
class TripService extends ChangeNotifier {
  final GpsService gps;
  TripService(this.gps) {
    gps.addListener(_onGps);
  }

  bool active = false;
  double distM = 0, maxMps = 0;
  int movingS = 0;
  DateTime? startedAt;
  Position? _last;
  DateTime? _lastTick, _lastSave;

  bool get hasData => startedAt != null;
  double get avgMps => movingS > 0 ? distM / movingS : 0;

  Future<void> load() async {
    final s = (await SharedPreferences.getInstance()).getString('orbitdrive.trip');
    if (s == null) return;
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      distM = (m['dist'] as num).toDouble();
      maxMps = (m['max'] as num).toDouble();
      movingS = (m['moving'] as num).toInt();
      startedAt = m['start'] == null ? null : DateTime.tryParse(m['start'] as String);
      active = false; // resumes paused after a restart
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    _lastSave = DateTime.now();
    final p = await SharedPreferences.getInstance();
    if (!hasData) {
      await p.remove('orbitdrive.trip');
      return;
    }
    await p.setString(
      'orbitdrive.trip',
      jsonEncode({'dist': distM, 'max': maxMps, 'moving': movingS, 'start': startedAt?.toIso8601String()}),
    );
  }

  Future<bool> start() async {
    if (!gps.running && !await gps.setEnabled(true)) return false;
    startedAt ??= DateTime.now();
    active = true;
    _last = null;
    _lastTick = null;
    notifyListeners();
    await _save();
    return true;
  }

  Future<void> pause() async {
    active = false;
    notifyListeners();
    await _save();
  }

  Future<void> reset() async {
    active = false;
    distM = 0;
    maxMps = 0;
    movingS = 0;
    startedAt = null;
    _last = null;
    notifyListeners();
    await _save();
  }

  void _onGps() {
    if (!active) return;
    final p = gps.lastPosition;
    if (p == null || identical(p, _last)) return;
    final now = DateTime.now();
    if (p.accuracy <= 0 || p.accuracy > 25) return;
    final moving = p.speed >= 1.0; // ~3.6 km/h: walking pace and up counts as moving
    if (_lastTick != null && moving) movingS += now.difference(_lastTick!).inSeconds.clamp(0, 5);
    _lastTick = now;
    if (moving && p.speed > maxMps && p.speed < 100) maxMps = p.speed;
    if (_last != null) {
      final d = Geolocator.distanceBetween(_last!.latitude, _last!.longitude, p.latitude, p.longitude);
      if (d >= p.accuracy && d < 500) {
        distM += d;
        _last = p;
      } else if (d >= 500) {
        _last = p; // jump (tunnel, bad fix): restart from here
      }
    } else {
      _last = p;
    }
    if (_lastSave == null || now.difference(_lastSave!).inSeconds >= 30) unawaited(_save());
    notifyListeners();
  }

  @override
  void dispose() {
    gps.removeListener(_onGps);
    super.dispose();
  }
}
