// Data models shared by services, BLE sync and UI.

class SpeedSample {
  final double? mps; // null = no fix
  final double accuracyM;
  final DateTime fixTime;
  const SpeedSample({required this.mps, required this.accuracyM, required this.fixTime});
  double get ageS => DateTime.now().difference(fixTime).inMilliseconds / 1000.0;
  double? get kmh => mps == null ? null : mps! * 3.6;
}

enum WifiMode {
  off('Off', 'Wi-Fi radio stays off. Lowest power.'),
  eco('Eco', 'Connects only to refresh time and weather when your phone is not around, then turns the radio off.'),
  always('Always on', 'Stays connected so you can control it from the app over Wi-Fi. Uses the most battery.');

  const WifiMode(this.label, this.help);
  final String label, help;
  static WifiMode from(Object? v) => WifiMode.values[((v as num?)?.toInt() ?? 0).clamp(0, 2)];
}

enum PowerMode {
  performance('Performance', 'Full speed and animations on battery.'),
  balanced('Balanced', 'Slower CPU clock, dims before sleeping, LED off. Recommended.'),
  maxSaver('Max saver', 'Lowest CPU clock and frame rate, no animations, slow Bluetooth advertising, early dimming.');

  const PowerMode(this.label, this.help);
  final String label, help;
  static PowerMode from(Object? v) => PowerMode.values[((v as num?)?.toInt() ?? 1).clamp(0, 2)];
}

class DeviceSettings {
  /// face: 0 digital, 1 analog, 2 robot eyes only (animated).
  int brightness = 80, theme = 0, timeoutS = 60, standbyMin = 10, face = 0, alertKmh = 0;

  /// Pop-up card on the display when a notification (bit 0) or an incoming call (bit 1) arrives.
  int popup = 3, popupS = 8;

  /// Long text scrolls across the display (marquee) instead of being cut with "...".
  bool scroll = true;

  /// True when the device firmware knows the eyes face, pop-ups and scrolling (it reports "scroll").
  /// Older firmware rejects face 2, so the app only offers these when this is set.
  bool displayExtras = false;
  bool nightOn = false;
  int nightFrom = 22 * 60, nightTo = 6 * 60, nightBright = 15;
  bool mph = false, clock24 = true, preview = false;
  bool wifiEnabled = false, passSet = false, lanEnabled = false;
  WifiMode wifiMode = WifiMode.off;
  PowerMode powerMode = PowerMode.balanced;
  String ssid = '', locName = '';
  double? lat, lon;

  void updateFromJson(Map<String, dynamic> m) {
    brightness = (m['brightness'] as num?)?.toInt() ?? brightness;
    theme = (m['theme'] as num?)?.toInt() ?? theme;
    timeoutS = (m['timeout_s'] as num?)?.toInt() ?? timeoutS;
    mph = m['unit'] == 'mph';
    clock24 = m['clock24'] as bool? ?? clock24;
    preview = m['preview'] as bool? ?? preview;
    final w = m['wifi'];
    if (w is Map) {
      wifiEnabled = w['enabled'] as bool? ?? false;
      ssid = w['ssid'] as String? ?? '';
      passSet = w['pass_set'] as bool? ?? false;
      wifiMode = w.containsKey('mode') ? WifiMode.from(w['mode']) : (wifiEnabled ? WifiMode.always : WifiMode.off);
    }
    final p = m['power'];
    if (p is Map) {
      powerMode = PowerMode.from(p['mode']);
      standbyMin = (p['standby_min'] as num?)?.toInt() ?? standbyMin;
    }
    final l = m['loc'];
    if (l is Map) {
      lat = (l['lat'] as num?)?.toDouble();
      lon = (l['lon'] as num?)?.toDouble();
      locName = l['name'] as String? ?? '';
    }
    face = (m['face'] as num?)?.toInt() ?? face;
    displayExtras = m.containsKey('scroll');
    popup = ((m['popup'] as num?)?.toInt() ?? popup).clamp(0, 3);
    popupS = ((m['popup_s'] as num?)?.toInt() ?? popupS).clamp(3, 30);
    scroll = m['scroll'] as bool? ?? scroll;
    alertKmh = (m['alert_kmh'] as num?)?.toInt() ?? alertKmh;
    final nt = m['night'];
    if (nt is Map) {
      nightOn = nt['on'] as bool? ?? false;
      nightFrom = (nt['from'] as num?)?.toInt() ?? nightFrom;
      nightTo = (nt['to'] as num?)?.toInt() ?? nightTo;
      nightBright = (nt['bright'] as num?)?.toInt() ?? nightBright;
    }
    final n = m['lan'];
    if (n is Map) lanEnabled = n['enabled'] as bool? ?? false;
  }

  bool get notifPopup => (popup & 1) != 0;
  set notifPopup(bool on) => popup = on ? popup | 1 : popup & ~1;
  bool get callPopup => (popup & 2) != 0;
  set callPopup(bool on) => popup = on ? popup | 2 : popup & ~2;

  /// "cfg" message for the CONFIG characteristic (unframed): display + power settings only.
  Map<String, Object?> toCfg() => {
    'v': 1,
    't': 'cfg',
    'brightness': brightness,
    'theme': theme,
    'unit': mph ? 'mph' : 'kmh',
    'clock24': clock24,
    'preview': preview,
    'timeout_s': timeoutS,
    'power': {'mode': powerMode.index, 'standby_min': standbyMin},
    'face': displayExtras ? face : face.clamp(0, 1),
    if (displayExtras) ...{'popup': popup, 'popup_s': popupS, 'scroll': scroll},
    'alert_kmh': alertKmh,
    'night': {'on': nightOn, 'from': nightFrom, 'to': nightTo, 'bright': nightBright},
  };

  /// Wi-Fi credentials + mode. Only ever sent over the encrypted BLE link.
  static Map<String, Object?> wifiCfg({required String ssid, required String pass, required WifiMode mode}) => {
    'v': 1,
    't': 'cfg',
    'wifi': {'enabled': true, 'ssid': ssid, 'pass': pass, 'mode': mode.index},
  };

  /// Phone hotspot (tried first whenever it is on). Credentials only over encrypted BLE.
  static Map<String, Object?> hotspotCfg({required String ssid, required String pass, bool enabled = true}) => {
    'v': 1,
    't': 'cfg',
    'hotspot': {'enabled': enabled, 'ssid': ssid, 'pass': pass},
  };
  static Map<String, Object?> hotspotEnableCfg(bool enabled) => {
    'v': 1,
    't': 'cfg',
    'hotspot': {'enabled': enabled},
  };
  static Map<String, Object?> wifiModeCfg(WifiMode mode) => {
    'v': 1,
    't': 'cfg',
    'wifi': {'mode': mode.index},
  };
  static Map<String, Object?> wifiForgetCfg() => {
    'v': 1,
    't': 'cfg',
    'wifi': {'enabled': false, 'ssid': '', 'pass': '', 'mode': 0},
  };

  /// Location (rounded to 0.01 deg, about 1 km) + time zone for the device's own weather/time over Wi-Fi.
  static Map<String, Object?> locationCfg({required double lat, required double lon, String name = '', required int tzMinutes}) => {
    'v': 1,
    't': 'cfg',
    'loc': {'lat': double.parse(lat.toStringAsFixed(2)), 'lon': double.parse(lon.toStringAsFixed(2)), if (name.isNotEmpty) 'name': name},
    'tz': tzMinutes,
  };
}
