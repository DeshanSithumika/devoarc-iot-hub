import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/weather_data.dart';

/// Current weather from Open-Meteo (documented API, no key needed: https://open-meteo.com/en/docs).
/// Open-Meteo's free tier is for NON-COMMERCIAL use; a commercial release needs their paid plan or another
/// provider (docs/21_KNOWN_LIMITATIONS L16). The phone is the only internet client; the device never sees a key.
class WeatherService extends ChangeNotifier {
  static const refresh = Duration(minutes: 15);
  final http.Client _client;
  WeatherService({http.Client? client}) : _client = client ?? http.Client();
  WeatherData? current;
  String? error;
  DateTime? _lastFetch;
  double? _lat, _lon;

  /// Fetches when 15 min passed or the phone moved more than about 5 km since the last fetch.
  Future<void> maybeRefresh(double lat, double lon) async {
    final moved = _lat == null || (lat - _lat!).abs() > 0.05 || (lon - _lon!).abs() > 0.05;
    final since = _lastFetch == null ? null : DateTime.now().difference(_lastFetch!);
    // normal refresh every 15 min; after a failure (no internet yet, timeout) retry after 1 min
    final due = since == null || since > refresh || (error != null && since > const Duration(minutes: 1));
    if (!moved && !due) return;
    await fetch(lat, lon);
  }

  Future<void> fetch(double lat, double lon) async {
    _lastFetch = DateTime.now();
    _lat = lat;
    _lon = lon;
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat.toStringAsFixed(3), // ~100 m: enough for weather, less precise location sent
      'longitude': lon.toStringAsFixed(3),
      'current': 'temperature_2m,weather_code',
      'timeformat': 'unixtime',
    });
    try {
      final r = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      current = parse(r.body);
      error = null;
    } catch (e) {
      error = 'Weather unavailable ($e)'; // keep the last value; the device marks it stale by its timestamp
    }
    notifyListeners();
  }

  /// Parses an Open-Meteo "current" response. Public for unit tests.
  static WeatherData parse(String body) {
    final m = jsonDecode(body) as Map<String, dynamic>;
    final c = m['current'] as Map<String, dynamic>;
    final code = (c['weather_code'] as num).toInt();
    final (cond, text) = wmoToCondition(code);
    return WeatherData(tempC: (c['temperature_2m'] as num).toDouble(), cond: cond, text: text, ts: (c['time'] as num).toInt());
  }

  /// WMO weather interpretation codes (Open-Meteo docs) -> firmware condition names.
  static (String, String) wmoToCondition(int code) {
    if (code == 0) return ('clear', 'Clear');
    if (code == 1 || code == 2) return ('partly', 'Partly cloudy');
    if (code == 3) return ('cloudy', 'Cloudy');
    if (code == 45 || code == 48) return ('fog', 'Fog');
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return ('rain', 'Rain');
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) return ('snow', 'Snow');
    if (code >= 95 && code <= 99) return ('storm', 'Thunderstorm');
    return ('unknown', 'Unknown');
  }
}
