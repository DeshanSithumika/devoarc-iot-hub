import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/firmware_image.dart';

enum FwPhase { idle, starting, wifi, download, verify, restarting, done, failed }

/// Firmware update over Wi-Fi.
///  1. The app gets a firmware image: built into the app (assets/firmware), a .bin file on the phone, or a link.
///  2. It serves the file on a one-time HTTP address on the phone (random path) and sends the address, size and
///     SHA-256 to the OrbitDrive over the encrypted Bluetooth link.
///  3. The OrbitDrive joins its saved Wi-Fi or the phone hotspot, downloads the file, checks the size and SHA-256,
///     installs it and restarts. The app waits for it to reconnect and checks the new version.
class FirmwareUpdateService extends ChangeNotifier {
  final BleManager ble;
  FirmwareUpdateService(this.ble) {
    ble.addListener(_onLink);
  }

  FirmwareImage? image;
  FirmwareImage? bundled;           // the image shipped in the app for the connected board (if any)
  bool bundledChecked = false;
  FwPhase phase = FwPhase.idle;
  int devicePct = 0, servedBytes = 0;
  String? error, lastHost;
  String? _expectVersion;
  HttpServer? _server;
  Timer? _timeout;
  DateTime? _lastProgress;
  bool _sawDisconnect = false;

  String get deviceBoard => (ble.fwInfo['board'] as String?) ?? '';
  String get deviceVersion => (ble.fwInfo['fw'] as String?) ?? '';
  bool get busy => const [FwPhase.starting, FwPhase.wifi, FwPhase.download, FwPhase.verify, FwPhase.restarting].contains(phase);
  bool get bundledIsNewer => bundled != null && deviceVersion.isNotEmpty && compareVersions(bundled!.version, deviceVersion) > 0;

  // ------------------------------------------------------------------ getting the firmware
  /// Firmware shipped inside the app: assets/firmware/orbitdrive/manifest.json + `<board>.bin` (scripts/build/bundle_firmware.sh).
  Future<void> loadBundled() async {
    bundledChecked = true;
    bundled = null;
    try {
      final manifest = jsonDecode(await rootBundle.loadString('assets/firmware/orbitdrive/manifest.json')) as Map<String, dynamic>;
      for (final e in (manifest['firmware'] as List? ?? const [])) {
        final m = (e as Map).cast<String, dynamic>();
        if (m['board'] != deviceBoard) continue;
        final data = await rootBundle.load('assets/firmware/orbitdrive/${m['file']}');
        bundled = FirmwareImage.parse(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), source: 'Built into the app');
      }
    } catch (e) {
      debugPrint('[fw] no bundled firmware: $e');
    }
    notifyListeners();
  }

  void useBundled() {
    if (bundled == null) return;
    _select(bundled!);
  }

  Future<void> pickFile() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.xFile.readAsBytes();
    _tryParse(bytes, 'File: ${f.name}');
  }

  Future<void> download(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) return _fail('Enter a full http(s) link to a .bin file.');
    error = null;
    phase = FwPhase.starting;
    notifyListeners();
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      phase = FwPhase.idle;
      _tryParse(res.bodyBytes, 'Downloaded: ${uri.pathSegments.isEmpty ? uri.host : uri.pathSegments.last}');
    } catch (e) {
      _fail('Download failed: $e');
    }
  }

  void _tryParse(Uint8List bytes, String source) {
    try {
      _select(FirmwareImage.parse(bytes, source: source));
    } on FormatException catch (e) {
      _fail(e.message);
    }
  }

  void _select(FirmwareImage img) {
    image = img;
    error = null;
    phase = FwPhase.idle;
    notifyListeners();
  }

  /// Why the selected image cannot be sent, or null when it can.
  String? get blocker {
    final img = image;
    if (img == null) return 'Choose a firmware first.';
    if (!ble.ready) return 'Connect the OrbitDrive over Bluetooth first.';
    if (deviceBoard.isNotEmpty && img.board != deviceBoard) return 'This firmware is for "${img.board}", but your OrbitDrive is "$deviceBoard".';
    final wifi = ble.deviceConfig['wifi'] as Map?, hs = ble.deviceConfig['hotspot'] as Map?;
    final hasWifi = ((wifi?['ssid'] as String?) ?? '').isNotEmpty || ((hs?['ssid'] as String?) ?? '').isNotEmpty;
    if (!hasWifi) return 'Set up Wi-Fi on the OrbitDrive first (Device > Wi-Fi in the OrbitDrive module). Your phone hotspot works too.';
    return null;
  }

  // ------------------------------------------------------------------ update
  Future<void> start() async {
    final img = image;
    if (img == null || blocker != null || busy) return;
    error = null;
    devicePct = 0;
    servedBytes = 0;
    lastHost = null;
    _expectVersion = img.version;
    phase = FwPhase.starting;
    notifyListeners();
    try {
      await _stopServer();
      final token = List.generate(16, (_) => Random.secure().nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      final path = '/fw-$token.bin';
      final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      _server = server;
      server.listen((req) => _serve(req, path, img));
      final hosts = await _localAddresses();
      if (hosts.isEmpty) throw Exception('This phone is not on Wi-Fi and its hotspot is off. Join the same Wi-Fi as the OrbitDrive or turn on the hotspot.');
      final msg = jsonEncode({
        'v': kProtocolVersion, 't': 'ota', 'seq': ble.nextSeq(),
        'hosts': hosts.take(5).toList(), 'port': server.port, 'path': path,
        'size': img.size, 'sha256': img.sha256Hex, 'ver': img.version,
      });
      debugPrint('[fw] serving ${img.size} bytes on port ${server.port}, hosts $hosts');
      if (!await ble.sendMessage(msg, withResponse: true)) throw Exception('Could not send the request over Bluetooth.');
      _armTimeout(const Duration(seconds: 70));
    } catch (e) {
      _fail('$e'.replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _serve(HttpRequest req, String path, FirmwareImage img) async {
    if (req.method != 'GET' || req.uri.path != path) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    lastHost = req.connectionInfo?.remoteAddress.address;
    req.response.headers.contentType = ContentType.binary;
    req.response.contentLength = img.size;
    const chunk = 8192;
    try {
      for (var o = 0; o < img.size; o += chunk) {
        final end = min(o + chunk, img.size);
        req.response.add(Uint8List.sublistView(img.bytes, o, end));
        await req.response.flush();
        servedBytes = end;
        if (phase == FwPhase.wifi || phase == FwPhase.starting) phase = FwPhase.download;
        _progressed();
      }
    } catch (e) {
      debugPrint('[fw] serve: $e');
    }
    await req.response.close();
  }

  /// Device -> phone progress: {"t":"ota","st":"wifi|download|verify|done|error","pct":n,"err":"..."}
  void onDeviceProgress(Map<String, dynamic> m) {
    if (phase == FwPhase.idle || phase == FwPhase.done) return;
    devicePct = (m['pct'] as num?)?.toInt() ?? devicePct;
    switch (m['st']) {
      case 'wifi':
        if (phase == FwPhase.starting) phase = FwPhase.wifi;
        break;
      case 'download':
        phase = FwPhase.download;
        break;
      case 'verify':
        phase = FwPhase.verify;
        break;
      case 'done':
        if (phase == FwPhase.restarting) return;
        phase = FwPhase.restarting;
        _sawDisconnect = false;
        _stopServer();
        _armTimeout(const Duration(seconds: 60));
        break;
      case 'error':
        _fail(_errorText(m['err'] as String?));
        return;
    }
    _progressed();
  }

  void _progressed() {
    _lastProgress = DateTime.now();
    if (phase == FwPhase.download || phase == FwPhase.verify) _armTimeout(const Duration(seconds: 40));
    notifyListeners();
  }

  void _onLink() {
    if (phase != FwPhase.restarting) return;
    if (!ble.ready) {
      _sawDisconnect = true;
      return;
    }
    if (_sawDisconnect) {
      final v = deviceVersion;
      if (_expectVersion == null || v == _expectVersion) {
        _timeout?.cancel();
        phase = FwPhase.done;
        bundledChecked = false;
        notifyListeners();
      } else if (v.isNotEmpty) {
        _fail('The OrbitDrive restarted but still runs $v. The new firmware did not start, so it went back to the old one.');
      }
    }
  }

  void _armTimeout(Duration d) {
    _timeout?.cancel();
    _timeout = Timer(d, () {
      if (!busy) return;
      _fail(switch (phase) {
        FwPhase.starting || FwPhase.wifi => 'The OrbitDrive could not reach this phone over Wi-Fi. Make sure both are on the same Wi-Fi (or the OrbitDrive is on this phone\'s hotspot).',
        FwPhase.restarting => 'The OrbitDrive did not reconnect after restarting. Check it is powered and open this screen again.',
        _ => 'The update stopped responding.',
      });
    });
  }

  String _errorText(String? code) => switch (code) {
        'NO_WIFI_SETUP' => 'The OrbitDrive has no Wi-Fi set up. Add your Wi-Fi or phone hotspot first.',
        'WIFI_NOT_CONNECTED' => 'The OrbitDrive could not join its Wi-Fi. Check the network is in range.',
        'PHONE_NOT_REACHABLE' => 'The OrbitDrive is on Wi-Fi but cannot reach this phone. Put both on the same network (or use the phone hotspot).',
        'HASH_MISMATCH' => 'The downloaded file did not match (checksum). Nothing was installed. Try again.',
        'SIZE_MISMATCH' || 'DOWNLOAD_INCOMPLETE' => 'The download was interrupted. Nothing was installed. Try again.',
        'BATTERY_LOW' => 'Battery too low for an update. Plug the OrbitDrive into USB power.',
        'NO_SPACE' || 'BAD_SIZE' => 'The firmware is too large for this OrbitDrive.',
        'FLASH_WRITE' => 'Writing to the OrbitDrive memory failed. Try again.',
        _ => 'Update failed on the OrbitDrive (${code ?? 'unknown'}). The current firmware is still installed.',
      };

  /// IPv4 addresses this phone can be reached on (Wi-Fi and hotspot interfaces first, no mobile data).
  Future<List<String>> _localAddresses() async {
    final out = <(int, String)>[];
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      final n = i.name.toLowerCase();
      if (n.startsWith('rmnet') || n.startsWith('pdp') || n.startsWith('ccmni') || n.startsWith('lo')) continue;
      for (final a in i.addresses) {
        final ip = a.address;
        final private = ip.startsWith('10.') || ip.startsWith('192.168.') || RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip);
        if (!private || a.isLoopback) continue;
        final rank = (n.startsWith('wlan') || n.startsWith('en') || n.startsWith('ap') || n.startsWith('swlan')) ? 0 : 1;
        out.add((rank, ip));
      }
    }
    out.sort((a, b) => a.$1 - b.$1);
    return out.map((e) => e.$2).toSet().toList();
  }

  void _fail(String msg) {
    _timeout?.cancel();
    _stopServer();
    error = msg;
    phase = FwPhase.failed;
    notifyListeners();
  }

  Future<void> _stopServer() async {
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }

  void reset() {
    if (busy) return;
    phase = FwPhase.idle;
    error = null;
    notifyListeners();
  }

  DateTime? get lastProgress => _lastProgress;

  @override
  void dispose() {
    _timeout?.cancel();
    _stopServer();
    ble.removeListener(_onLink);
    super.dispose();
  }
}
