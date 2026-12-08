// OrbitDrive BLE protocol v1 - Dart side. MUST match the firmware:
//   hardware/firmware/orbitdrive-firmware/include/ble_protocol.h      (UUIDs)
//   hardware/firmware/orbitdrive-firmware/lib/orbit_protocol/         (framing, fields, limits, command names)
//   docs/08_BLE_PROTOCOL.md                                            (specification)
// scripts/validation/check_protocol_sync.py verifies UUIDs and command names; the firmware native test
// test_app_vectors parses messages produced by tool/export_protocol_vectors.dart.
// Pure Dart (no Flutter imports) so it runs in `dart run` tools and unit tests.
import 'dart:convert';
import 'dart:typed_data';

const int kProtocolVersion = 1;
const int kMaxMessage = 1024;
const int kFrameHeader = 2;
const int kFlagFirst = 0x01;
const int kFlagLast = 0x02;
const int kMaxChunks = 63;

class OrbitUuids {
  static const service = '4f520001-0b1e-4d72-9a0c-0d0e7ac0a7e1';
  static const rx = '4f520002-0b1e-4d72-9a0c-0d0e7ac0a7e1';
  static const tx = '4f520003-0b1e-4d72-9a0c-0d0e7ac0a7e1';
  static const status = '4f520004-0b1e-4d72-9a0c-0d0e7ac0a7e1';
  static const config = '4f520005-0b1e-4d72-9a0c-0d0e7ac0a7e1';
  static const fwInfo = '4f520006-0b1e-4d72-9a0c-0d0e7ac0a7e1';
}

enum OrbitCommand {
  nextScreen('NEXT_SCREEN'),
  previousScreen('PREVIOUS_SCREEN'),
  playPause('PLAY_PAUSE'),
  nextTrack('NEXT_TRACK'),
  previousTrack('PREVIOUS_TRACK'),
  setBrightness('SET_BRIGHTNESS'),
  setTheme('SET_THEME'),
  setSpeedUnit('SET_SPEED_UNIT'),
  setClockFormat('SET_CLOCK_FORMAT'),
  setNotifPreview('SET_NOTIF_PREVIEW'),
  clearNotifications('CLEAR_NOTIFICATIONS'),
  requestStatus('REQUEST_STATUS'),
  ping('PING'),
  wifiScan('WIFI_SCAN'),
  syncNow('SYNC_NOW'),
  standby('STANDBY'),
  identify('IDENTIFY'),
  showScreen('SHOW_SCREEN'),
  timerStart('TIMER_START'),
  timerCancel('TIMER_CANCEL');

  const OrbitCommand(this.wire);
  final String wire;
  static OrbitCommand? fromWire(String? s) {
    for (final c in OrbitCommand.values) {
      if (c.wire == s) return c;
    }
    return null;
  }
}

/// Field limits enforced by the device (it truncates; the app truncates first so users see what the device shows).
class Limits {
  static const title = 64, artist = 48, app = 24, preview = 80, caller = 32, cond = 20, ssid = 32, pass = 64, locName = 24, text = 80;
}

/// Weather condition names understood by the firmware.
const weatherConditions = ['clear', 'partly', 'cloudy', 'rain', 'storm', 'fog', 'snow', 'wind'];

/// Notification categories understood by the firmware.
const notificationCategories = ['msg', 'call', 'email', 'social', 'calendar', 'nav', 'other'];

/// Truncates to [maxBytes] of UTF-8 without splitting a character (same rule as the firmware).
String truncateUtf8(String s, int maxBytes) {
  final bytes = utf8.encode(s);
  if (bytes.length <= maxBytes) return s;
  var n = maxBytes;
  while (n > 0 && (bytes[n] & 0xC0) == 0x80) {
    n--;
  }
  return utf8.decode(bytes.sublist(0, n));
}

// ---------------------------------------------------------------- framing
/// Splits a JSON message into frames of at most [maxFrame] bytes (ATT MTU - 3).
List<Uint8List> encodeFrames(String json, int seq, int maxFrame) {
  final payload = utf8.encode(json);
  if (payload.length > kMaxMessage) throw ArgumentError('message ${payload.length} B > $kMaxMessage B');
  if (maxFrame <= kFrameHeader) throw ArgumentError('frame too small');
  final per = maxFrame - kFrameHeader;
  final chunks = payload.isEmpty ? 1 : (payload.length + per - 1) ~/ per;
  if (chunks > kMaxChunks + 1) throw ArgumentError('too many chunks');
  final out = <Uint8List>[];
  for (var i = 0; i < chunks; i++) {
    final off = i * per;
    final end = (off + per < payload.length) ? off + per : payload.length;
    final f = Uint8List(kFrameHeader + end - off);
    f[0] = seq & 0xFF;
    f[1] = (i << 2) | (i == 0 ? kFlagFirst : 0) | (i == chunks - 1 ? kFlagLast : 0);
    f.setRange(kFrameHeader, f.length, payload, off);
    out.add(f);
  }
  return out;
}

/// Reassembles device -> phone frames. Returns the complete JSON string, or null while incomplete/after an error.
class FrameAssembler {
  final _buf = BytesBuilder(copy: false);
  int _seq = -1, _next = 0;
  bool _active = false;
  int errors = 0;

  String? feed(List<int> frame) {
    if (frame.length < kFrameHeader) return _fail();
    final seq = frame[0], flags = frame[1], chunk = flags >> 2;
    final first = flags & kFlagFirst != 0, last = flags & kFlagLast != 0;
    if (first) {
      if (chunk != 0) return _fail();
      _buf.clear();
      _active = true;
      _seq = seq;
      _next = 0;
    } else if (!_active || seq != _seq || chunk != _next) {
      return _fail();
    }
    if (_buf.length + frame.length - kFrameHeader > kMaxMessage) return _fail();
    _buf.add(frame.sublist(kFrameHeader));
    _next = chunk + 1;
    if (last) {
      _active = false;
      return utf8.decode(_buf.takeBytes(), allowMalformed: true);
    }
    return null;
  }

  String? _fail() {
    errors++;
    _active = false;
    _buf.clear();
    return null;
  }
}

// ---------------------------------------------------------------- phone -> device builders
class DashBuilder {
  final Map<String, Object?> _m;
  DashBuilder(int seq) : _m = {'v': kProtocolVersion, 't': 'dash', 'seq': seq};

  void time(DateTime now) {
    _m['time'] = {'epoch': now.toUtc().millisecondsSinceEpoch ~/ 1000, 'tz': now.timeZoneOffset.inMinutes};
  }

  /// Trip computer summary (computed on the phone from GPS).
  void trip({required bool active, required double distM, required int durS, required double avgMps, required double maxMps}) {
    _m['trip'] = {
      'on': active,
      'dist': double.parse(distM.clamp(0, 1e7).toStringAsFixed(1)),
      'dur': durS.clamp(0, 864000),
      'avg': double.parse(avgMps.clamp(0, 100).toStringAsFixed(2)),
      'max': double.parse(maxMps.clamp(0, 100).toStringAsFixed(2)),
    };
  }

  /// [mps] null = no GPS fix ("unavailable" on the device).
  void speed(double? mps, {double accuracyM = 0, double ageS = 0}) {
    if (mps == null) {
      _m['speed'] = {'mps': null};
    } else {
      _m['speed'] = {
        'mps': double.parse(mps.clamp(0, 100).toStringAsFixed(2)),
        'acc': double.parse(accuracyM.clamp(0, 10000).toStringAsFixed(1)),
        'age': double.parse(ageS.clamp(0, 3600).toStringAsFixed(1)),
      };
    }
  }

  void weather({required double tempC, required String cond, required String text, required int ts}) {
    _m['weather'] = {
      'temp': double.parse(tempC.clamp(-60, 70).toStringAsFixed(1)),
      'cond': weatherConditions.contains(cond) ? cond : 'unknown',
      'text': truncateUtf8(text, Limits.cond),
      'ts': ts,
    };
  }

  void media({required String title, required String artist, required bool playing}) {
    _m['media'] = {'title': truncateUtf8(title, Limits.title), 'artist': truncateUtf8(artist, Limits.artist), 'playing': playing};
  }

  void notifications({
    required int count,
    required String cat,
    required String app,
    required bool call,
    String caller = '',
    String preview = '',
  }) {
    _m['notif'] = {
      'count': count.clamp(0, 999),
      'cat': notificationCategories.contains(cat) ? cat : 'other',
      'app': truncateUtf8(app, Limits.app),
      'call': call,
      'caller': truncateUtf8(caller, Limits.caller),
      'preview': truncateUtf8(preview, Limits.preview),
    };
  }

  bool get hasContent => _m.length > 3;
  String build() => jsonEncode(_m);
}

String buildCommand(int seq, OrbitCommand c, {int? value}) =>
    jsonEncode({'v': kProtocolVersion, 't': 'cmd', 'seq': seq, 'cmd': c.wire, 'val': ?value});

String buildPing(int seq) => jsonEncode({'v': kProtocolVersion, 't': 'ping', 'seq': seq});

/// Text message shown full-screen on the device for [seconds] (2..300).
String buildTextMessage(int seq, String text, {int seconds = 10}) => jsonEncode({
  'v': kProtocolVersion,
  't': 'msg',
  'seq': seq,
  'text': truncateUtf8(text.trim(), Limits.text),
  'secs': seconds.clamp(2, 300),
});

// ---------------------------------------------------------------- device -> phone
enum DeviceMessageType { command, ack, error, status, config, wifiScan, ota, unknown }

class DeviceMessage {
  final DeviceMessageType type;
  final int seq;
  final OrbitCommand? command;
  final String? errorCode;
  final Map<String, dynamic> raw;
  const DeviceMessage(this.type, this.seq, this.raw, {this.command, this.errorCode});

  static DeviceMessage parse(String json) {
    Map<String, dynamic> m;
    try {
      final d = jsonDecode(json);
      if (d is! Map<String, dynamic>) return DeviceMessage(DeviceMessageType.unknown, 0, const {});
      m = d;
    } on FormatException {
      return DeviceMessage(DeviceMessageType.unknown, 0, const {});
    }
    if (m['v'] != kProtocolVersion) return DeviceMessage(DeviceMessageType.unknown, 0, m);
    final seq = (m['seq'] as num?)?.toInt() ?? 0;
    switch (m['t']) {
      case 'cmd':
        return DeviceMessage(DeviceMessageType.command, seq, m, command: OrbitCommand.fromWire(m['cmd'] as String?));
      case 'ack':
        return DeviceMessage(DeviceMessageType.ack, seq, m);
      case 'err':
        return DeviceMessage(DeviceMessageType.error, seq, m, errorCode: m['code'] as String?);
      case 'status':
        return DeviceMessage(DeviceMessageType.status, seq, m);
      case 'cfg':
        return DeviceMessage(DeviceMessageType.config, seq, m);
      case 'wifi_scan':
        return DeviceMessage(DeviceMessageType.wifiScan, seq, m);
      case 'ota':
        return DeviceMessage(DeviceMessageType.ota, seq, m);
      default:
        return DeviceMessage(DeviceMessageType.unknown, seq, m);
    }
  }
}

/// One network from the device's Wi-Fi scan.
class WifiNetwork {
  final String ssid;
  final int rssi;
  final bool locked;
  const WifiNetwork(this.ssid, this.rssi, this.locked);
  static List<WifiNetwork> listFrom(Map<String, dynamic> m) => [
    for (final a in (m['aps'] as List? ?? const []))
      if (a is Map) WifiNetwork('${a['s'] ?? ''}', (a['r'] as num?)?.toInt() ?? -100, a['l'] as bool? ?? true),
  ];
  int get bars => rssi > -60
      ? 4
      : rssi > -70
      ? 3
      : rssi > -80
      ? 2
      : 1;
}

/// Device Wi-Fi link state (STATUS "wifi.st").
enum WifiLinkState {
  off('Off'),
  connecting('Connecting…'),
  connected('Connected'),
  wrongPassword('Wrong password'),
  noNetwork('Network not found'),
  failed('Connection failed'),
  idle('Sleeping (Eco)');

  const WifiLinkState(this.label);
  final String label;
  static WifiLinkState from(Object? v) {
    final i = (v as num?)?.toInt() ?? 0;
    return i >= 0 && i < values.length ? values[i] : off;
  }
}
