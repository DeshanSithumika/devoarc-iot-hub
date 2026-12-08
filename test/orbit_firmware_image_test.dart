import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/firmware_image.dart';

void main() {
  test('parses the board and version tag from a real build', () {
    final f = File('assets/firmware/orbitdrive/ta-c3-supermini.bin');
    if (!f.existsSync()) return;
    final img = FirmwareImage.parse(f.readAsBytesSync(), source: 'test');
    expect(img.board, 'ta-c3-supermini');
    expect(img.version, isNotEmpty);
    expect(img.sha256Hex.length, 64);
  });
  test('rejects files that are not OrbitDrive firmware', () {
    expect(() => FirmwareImage.parse(Uint8List(8000), source: 't'), throwsFormatException);
    final b = Uint8List(8000)..[0] = 0xE9;
    expect(() => FirmwareImage.parse(b, source: 't'), throwsFormatException);
  });
  test('version compare', () {
    expect(compareVersions('1.0.10', '1.0.9') > 0, isTrue);
    expect(compareVersions('1.0.1', '1.0.0-dev') > 0, isTrue);
    expect(compareVersions('1.0.0-dev', '1.0.0') < 0, isTrue);
    expect(compareVersions('1.0.1', '1.0.1'), 0);
  });
}
