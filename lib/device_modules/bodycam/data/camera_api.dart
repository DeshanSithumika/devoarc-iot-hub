import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/camera_status.dart';
import '../domain/recording_file.dart';

class CameraApiException implements Exception {
  final int? statusCode;
  final String message;
  CameraApiException(this.message, [this.statusCode]);
  @override
  String toString() => statusCode == null ? message : '$message ($statusCode)';
}

/// Client for the BodyCam local REST API (port 80) and MJPEG preview (port 81).
/// Every request carries an `Authorization: Bearer <token>` header.
class CameraApi {
  final String host;
  final String token;
  final http.Client _client;

  CameraApi({required this.host, required this.token, http.Client? client}) : _client = client ?? http.Client();

  static const _timeout = Duration(seconds: 5);

  Uri _u(String path, {int port = 80}) => Uri(scheme: 'http', host: host, port: port, path: path);
  Map<String, String> get _auth => {'Authorization': 'Bearer $token'};

  Future<Map<String, dynamic>> _json(http.Response r) async {
    if (r.statusCode == 401) throw CameraApiException('Wrong API token', 401);
    Map<String, dynamic> body = const {};
    try {
      final decoded = jsonDecode(r.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {}
    if (r.statusCode >= 400) {
      throw CameraApiException(body['error'] as String? ?? 'Request failed', r.statusCode);
    }
    return body;
  }

  Future<bool> ping() async {
    try {
      final r = await _client.get(_u('/api/ping')).timeout(const Duration(seconds: 2));
      return r.statusCode == 200 && r.body.contains('BodyCam');
    } catch (_) {
      return false;
    }
  }

  Future<CameraStatus> status() async {
    final r = await _client.get(_u('/api/status'), headers: _auth).timeout(_timeout);
    return CameraStatus.fromJson(await _json(r));
  }

  Future<String> startRecording() async {
    final r = await _client.post(_u('/api/record/start'), headers: _auth).timeout(_timeout);
    if (r.statusCode == 409) {
      throw CameraApiException('Camera could not start recording — check SD card');
    }
    return (await _json(r))['state'] as String? ?? '';
  }

  Future<String> stopRecording() async {
    final r = await _client.post(_u('/api/record/stop'), headers: _auth).timeout(_timeout);
    return (await _json(r))['state'] as String? ?? '';
  }

  Future<List<RecordingFile>> files() async {
    final r = await _client.get(_u('/api/files'), headers: _auth).timeout(_timeout);
    if (r.statusCode == 401) throw CameraApiException('Wrong API token', 401);
    if (r.statusCode != 200) throw CameraApiException('Could not list files', r.statusCode);
    final list = (jsonDecode(r.body) as List).cast<Map<String, dynamic>>();
    return list.map(RecordingFile.fromJson).toList()..sort((a, b) => b.id.compareTo(a.id));
  }

  Future<void> deleteFile(String id) async {
    final r = await _client.delete(_u('/api/files/$id'), headers: _auth).timeout(_timeout);
    await _json(r);
  }

  /// Streams a recording to [dest]. [onProgress] receives 0..1 (based on [expectedSize]).
  Future<File> download(String id, File dest, int expectedSize, {void Function(double)? onProgress}) async {
    final req = http.Request('GET', _u('/api/files/$id'))..headers.addAll(_auth);
    final resp = await _client.send(req);
    if (resp.statusCode != 200) {
      final body = await resp.stream.bytesToString();
      await _json(http.Response(body, resp.statusCode));
    }
    final sink = dest.openWrite();
    var received = 0;
    try {
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (expectedSize > 0) onProgress?.call((received / expectedSize).clamp(0, 1));
      }
    } finally {
      await sink.close();
    }
    return dest;
  }

  Future<CameraSettings> settings() async {
    final r = await _client.get(_u('/api/settings'), headers: _auth).timeout(_timeout);
    return CameraSettings.fromJson(await _json(r));
  }

  Future<CameraSettings> updateSettings(CameraSettings s) async {
    final r = await _client
        .post(_u('/api/settings'), headers: {..._auth, 'Content-Type': 'application/json'}, body: jsonEncode(s.toJson()))
        .timeout(_timeout);
    return CameraSettings.fromJson(await _json(r));
  }

  /// The ESP32-CAM has no battery-backed clock; give it the phone's time so
  /// recordings get correct file timestamps.
  Future<void> syncTime() async {
    final now = DateTime.now();
    final r = await _client
        .post(
          _u('/api/time'),
          headers: {..._auth, 'Content-Type': 'application/json'},
          body: jsonEncode({'epoch': now.millisecondsSinceEpoch ~/ 1000, 'tzOffsetMinutes': now.timeZoneOffset.inMinutes}),
        )
        .timeout(_timeout);
    await _json(r);
  }

  /// Live preview: parses the multipart MJPEG stream into individual JPEG frames.
  /// Cancel the subscription to close the connection.
  Stream<Uint8List> preview() {
    late StreamController<Uint8List> ctrl;
    http.Client? streamClient;
    StreamSubscription<List<int>>? sub;

    Future<void> start() async {
      streamClient = http.Client();
      try {
        final req = http.Request('GET', _u('/api/preview', port: 81))..headers.addAll(_auth);
        final resp = await streamClient!.send(req);
        if (resp.statusCode != 200) {
          ctrl.addError(CameraApiException(resp.statusCode == 401 ? 'Wrong API token' : 'Preview unavailable', resp.statusCode));
          await ctrl.close();
          return;
        }
        final parser = MjpegParser();
        sub = resp.stream.listen(
          (chunk) {
            for (final frame in parser.add(chunk)) {
              if (!ctrl.isClosed) ctrl.add(frame);
            }
          },
          onError: (Object e) => ctrl.isClosed ? null : ctrl.addError(e),
          onDone: () => ctrl.isClosed ? null : ctrl.close(),
          cancelOnError: true,
        );
      } catch (e) {
        if (!ctrl.isClosed) {
          ctrl.addError(e);
          await ctrl.close();
        }
      }
    }

    ctrl = StreamController<Uint8List>(
      onListen: start,
      onCancel: () async {
        await sub?.cancel();
        streamClient?.close();
      },
    );
    return ctrl.stream;
  }

  /// Forget the joined hotspot / router; the camera reboots to its own Wi-Fi only.
  Future<void> forgetNetwork() async {
    final r = await _client.post(_u('/api/wifi/forget'), headers: _auth).timeout(_timeout);
    await _json(r);
  }

  void close() => _client.close();
}

/// Incremental parser for multipart/x-mixed-replace JPEG streams that use
/// Content-Length part headers (as the BodyCam firmware does).
class MjpegParser {
  Uint8List _data = Uint8List(0);
  static final _headerEnd = ascii.encode('\r\n\r\n');

  List<Uint8List> add(List<int> chunk) {
    final merged = Uint8List(_data.length + chunk.length)
      ..setRange(0, _data.length, _data)
      ..setRange(_data.length, _data.length + chunk.length, chunk);
    _data = merged;
    final frames = <Uint8List>[];
    while (true) {
      final he = _indexOf(_data, _headerEnd, 0);
      if (he < 0) break;
      final headers = latin1.decode(_data.sublist(0, he), allowInvalid: true);
      final m = RegExp(r'Content-Length:\s*(\d+)', caseSensitive: false).firstMatch(headers);
      if (m == null) {
        // Not a part header — skip past it.
        _data = _data.sublist(he + 4);
        continue;
      }
      final len = int.parse(m.group(1)!);
      final start = he + 4;
      if (_data.length < start + len) break; // wait for the rest of the frame
      frames.add(_data.sublist(start, start + len));
      _data = _data.sublist(start + len);
    }
    if (_data.length > 2 * 1024 * 1024) _data = Uint8List(0); // resync on garbage
    return frames;
  }

  static int _indexOf(Uint8List hay, List<int> needle, int from) {
    outer:
    for (var i = from; i <= hay.length - needle.length; i++) {
      for (var j = 0; j < needle.length; j++) {
        if (hay[i + j] != needle[j]) continue outer;
      }
      return i;
    }
    return -1;
  }
}
