import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// One OrbitDrive firmware image (.bin as written by `pio run`), checked before it is offered to the device.
/// Every image carries the marker `ORBITFW|<board>|<version>|` (firmware: src/services/ota_manager.cpp), so the
/// app can refuse a file built for another board before anything is sent.
class FirmwareImage {
  final Uint8List bytes;
  final String board, version, sha256Hex, source;
  FirmwareImage._(this.bytes, this.board, this.version, this.sha256Hex, this.source);

  int get size => bytes.length;

  static const _maxSize = 0x1E0000; // one OTA app slot (min_spiffs.csv)

  /// Throws [FormatException] with a user-readable reason when the file is not an OrbitDrive firmware.
  static FirmwareImage parse(Uint8List bytes, {required String source}) {
    if (bytes.length < 4096 || bytes[0] != 0xE9) {
      throw const FormatException('This is not an ESP32 firmware file (.bin from the OrbitDrive build).');
    }
    if (bytes.length > _maxSize) throw const FormatException('The file is too large for the OrbitDrive update slot.');
    final tag = _findTag(bytes);
    if (tag == null) throw const FormatException('This firmware is not an OrbitDrive build (no OrbitDrive tag inside).');
    return FirmwareImage._(bytes, tag.$1, tag.$2, sha256.convert(bytes).toString(), source);
  }

  static (String, String)? _findTag(Uint8List b) {
    const marker = 'ORBITFW|';
    final m = ascii.encode(marker);
    outer:
    for (var i = 0; i + m.length < b.length; i++) {
      for (var k = 0; k < m.length; k++) {
        if (b[i + k] != m[k]) continue outer;
      }
      final end = (i + 80).clamp(0, b.length);
      final text = latin1.decode(b.sublist(i, end), allowInvalid: true);
      final parts = text.split('|');
      if (parts.length >= 4 && parts[1].isNotEmpty && parts[2].isNotEmpty) return (parts[1], parts[2]);
    }
    return null;
  }
}

/// Compares dotted versions ("1.0.10" > "1.0.9"); text after '-' sorts before the plain release.
int compareVersions(String a, String b) {
  List<int> nums(String v) => v.split('-').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final x = nums(a), y = nums(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  final pa = a.contains('-'), pb = b.contains('-');
  return pa == pb ? 0 : (pa ? -1 : 1);
}
