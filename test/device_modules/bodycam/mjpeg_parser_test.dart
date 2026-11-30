import 'dart:convert';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/device_modules/bodycam/domain/camera_status.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/data/camera_api.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> part(List<int> jpeg) => [
  ...ascii.encode('\r\n--devoarcframe\r\nContent-Type: image/jpeg\r\nContent-Length: ${jpeg.length}\r\n\r\n'),
  ...jpeg,
];

void main() {
  test('parses frames split across arbitrary chunk boundaries', () {
    final a = List<int>.generate(1500, (i) => i % 251);
    final b = List<int>.generate(777, (i) => (i * 7) % 253);
    final stream = [...part(a), ...part(b), ...part(a)];
    final p = MjpegParser();
    final out = <Uint8List>[];
    for (var i = 0; i < stream.length; i += 97) {
      out.addAll(p.add(stream.sublist(i, (i + 97).clamp(0, stream.length))));
    }
    expect(out.length, 3);
    expect(out[0], a);
    expect(out[1], b);
    expect(out[2], a);
  });

  test('parses firmware status JSON', () {
    final s = CameraStatus.fromJson(
      (jsonDecode(
        '{"state":"RECORDING","recording":true,"sd":{"mounted":true,"totalMB":30436,"freeMB":30000},'
        '"fps":11.8,"targetFps":12,"framesize":"VGA","currentFile":"BODY0003.AVI"}',
      ) as Map<String, dynamic>),
    );
    expect(s.recording, isTrue);
    expect(s.sdFreeMB, 30000);
    expect(s.currentFile, 'BODY0003.AVI');
  });
}
