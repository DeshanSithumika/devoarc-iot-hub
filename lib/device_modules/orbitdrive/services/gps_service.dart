import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';

/// Phone GPS speed (docs/01 F3, brief part 10). Validation: negative / missing speed or poor horizontal
/// accuracy -> "no fix"; stale fixes are aged on the device. Light smoothing for small steady changes only,
/// so genuine acceleration or braking is never hidden.
///
/// The user's on/off choice is remembered. While it is on, GPS restarts by itself when location services are
/// switched back on or the stream fails.
class GpsService extends ChangeNotifier {
  static const double maxAccuracyM = 50; // worse than this: not a usable speed fix
  static const double maxPlausibleMps = 100;
  StreamSubscription<Position>? _sub;
  StreamSubscription<ServiceStatus>? _serviceSub;
  Timer? _retry;
  SpeedSample? latest;
  Position? lastPosition;
  String? error;
  bool wanted = true; // user's choice (persisted)
  bool get running => _sub != null;
  double? _smoothed;

  Future<void> load() async {
    wanted = (await SharedPreferences.getInstance()).getBool('orbitdrive.gps_enabled') ?? true;
    if (_serviceSub == null && !kIsWeb) {
      try {
        _serviceSub = Geolocator.getServiceStatusStream().listen((s) {
          if (s == ServiceStatus.enabled && wanted) {
            start();
          } else if (s == ServiceStatus.disabled) {
            _stopStream();
            error = 'Location is switched off on the phone';
            latest = null;
            notifyListeners();
          }
        });
      } catch (_) {
        /* not supported on this platform */
      }
    }
  }

  /// User switch: remembers the choice, asks for permission if needed.
  Future<bool> setEnabled(bool on) async {
    wanted = on;
    await (await SharedPreferences.getInstance()).setBool('orbitdrive.gps_enabled', on);
    if (!on) {
      await stop();
      return false;
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.deniedForever) {
      error = 'Location permission is blocked. Allow it in Settings > Apps > DevoArc IoT Hub > Permissions.';
      notifyListeners();
      await Geolocator.openAppSettings();
      return false;
    }
    if (p == LocationPermission.denied) {
      error = 'Location permission not given';
      notifyListeners();
      return false;
    }
    return start();
  }

  /// Starts the position stream if the user wants GPS and permission + location services are available.
  Future<bool> start() async {
    if (_sub != null) return true;
    if (!wanted) return false;
    final p = await Geolocator.checkPermission();
    if (p != LocationPermission.always && p != LocationPermission.whileInUse) {
      error = 'Location permission not given';
      notifyListeners();
      return false;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      error = 'Location is switched off on the phone';
      notifyListeners();
      return false;
    }
    final LocationSettings settings = Platform.isAndroid
        ? AndroidSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 1),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'OrbitDrive is running',
              notificationText: 'Sending speed, time and alerts to your OrbitDrive',
              notificationIcon: AndroidResource(name: 'ic_stat_orbit', defType: 'drawable'),
              enableWakeLock: false,
              setOngoing: true,
            ),
          )
        : AppleSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            activityType: ActivityType.automotiveNavigation,
            distanceFilter: 0,
            pauseLocationUpdatesAutomatically: false,
            showBackgroundLocationIndicator: true,
          );
    try {
      _sub = Geolocator.getPositionStream(locationSettings: settings).listen(_onPosition, onError: _onError, cancelOnError: true);
    } catch (e) {
      _onError(e);
      return false;
    }
    error = null;
    notifyListeners();
    return true;
  }

  void _onError(Object e) {
    _stopStream();
    error = e is LocationServiceDisabledException
        ? 'Location is switched off on the phone'
        : e is PermissionDeniedException
        ? 'Location permission not given'
        : 'GPS error: $e';
    latest = SpeedSample(mps: null, accuracyM: 0, fixTime: DateTime.now());
    notifyListeners();
    // transient failures: try again shortly while the user still wants GPS
    _retry?.cancel();
    if (wanted) _retry = Timer(const Duration(seconds: 10), start);
  }

  void _stopStream() {
    _sub?.cancel();
    _sub = null;
  }

  Future<void> stop() async {
    _retry?.cancel();
    _stopStream();
    latest = null;
    error = null;
    notifyListeners();
  }

  void _onPosition(Position p) {
    lastPosition = p;
    final valid = p.speed >= 0 && p.speed <= maxPlausibleMps && p.accuracy > 0 && p.accuracy <= maxAccuracyM;
    double? mps;
    if (valid) {
      final prev = _smoothed;
      // smooth only small changes (< 1.5 m/s, about 5 km/h); larger steps pass through immediately
      _smoothed = (prev == null || (p.speed - prev).abs() >= 1.5) ? p.speed : prev * 0.4 + p.speed * 0.6;
      mps = _smoothed! < 0.3 ? 0 : _smoothed; // GPS jitter while stationary
    } else {
      _smoothed = null;
    }
    latest = SpeedSample(mps: mps, accuracyM: p.accuracy, fixTime: p.timestamp);
    if (error != null) error = null;
    notifyListeners();
  }

  /// Stops GPS and the location-service listener (module deactivated). [load] restarts them.
  Future<void> shutdown() async {
    await stop();
    await _serviceSub?.cancel();
    _serviceSub = null;
  }

  @override
  void dispose() {
    _retry?.cancel();
    _serviceSub?.cancel();
    _stopStream();
    super.dispose();
  }
}
