import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import 'setup_crypto.dart';

/// Must match firmware/DevoArcBodyCam/config.h.
class BodyCamBle {
  static const service = '6e0f0001-4b1e-4d8a-9c7a-6465766f6172';
  static const info = '6e0f0002-4b1e-4d8a-9c7a-6465766f6172';
  static const cred = '6e0f0003-4b1e-4d8a-9c7a-6465766f6172';
  static const status = '6e0f0004-4b1e-4d8a-9c7a-6465766f6172';
}

class ProvisionResult {
  final String ip;
  final String ssid;
  const ProvisionResult(this.ip, this.ssid);
}

class ProvisionException implements Exception {
  final String message;
  ProvisionException(this.message);
  @override
  String toString() => message;
}

/// Sends hotspot / home Wi-Fi credentials to a camera in Bluetooth setup mode
/// (long press on its button → REC LED triple-blinks). Uses universal_ble (BSD-3).
class BleProvisioner {
  final void Function(String step)? onStep;
  BleProvisioner({this.onStep});

  void _step(String s) => onStep?.call(s);

  Future<void> _ensureBluetooth() async {
    if (!await UniversalBle.hasPermissions()) await UniversalBle.requestPermissions();
    final state = await UniversalBle.getBluetoothAvailabilityState();
    switch (state) {
      case AvailabilityState.poweredOn:
        return;
      case AvailabilityState.unauthorized:
        throw ProvisionException('Allow Bluetooth for DevoArc BodyCam in your phone settings');
      case AvailabilityState.unsupported:
        throw ProvisionException('Bluetooth is not available on this phone');
      default:
        throw ProvisionException('Turn on Bluetooth and try again');
    }
  }

  Future<String> _find(String? apSsid) async {
    await _ensureBluetooth();
    _step('Looking for the camera…');
    final found = Completer<String>();
    final sub = UniversalBle.scanStream.listen((d) {
      // Prefer the camera we paired with: its Bluetooth name equals its Wi-Fi name.
      final match = apSsid == null || apSsid.isEmpty || d.name == apSsid;
      if (match && !found.isCompleted) found.complete(d.deviceId);
    });
    try {
      await UniversalBle.startScan(scanFilter: ScanFilter(withServices: [BodyCamBle.service]));
      return await found.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw ProvisionException('Camera not found. Hold its button for 2 seconds until the REC light triple-blinks, then try again.');
    } finally {
      await sub.cancel();
      await UniversalBle.stopScan();
    }
  }

  /// Joins [ssid]/[password]. Returns the camera's IP address on that network.
  Future<ProvisionResult> join({required String token, required String ssid, required String password, String? cameraApSsid}) =>
      _run(token, {'cmd': 'join', 'ssid': ssid, 'pass': password}, cameraApSsid);

  /// Makes the camera forget its saved network (back to its own Wi-Fi only).
  Future<void> forget({required String token, String? cameraApSsid}) async {
    await _run(token, {'cmd': 'forget'}, cameraApSsid);
  }

  Future<ProvisionResult> _run(String token, Map<String, dynamic> cmd, String? apSsid) async {
    final id = await _find(apSsid);
    _step('Connecting over Bluetooth…');
    await UniversalBle.connect(id, timeout: const Duration(seconds: 15));
    StreamSubscription<Uint8List>? sub;
    try {
      final services = await UniversalBle.discoverServices(id);
      if (!services.any((s) => s.uuid.toLowerCase() == BodyCamBle.service)) {
        throw ProvisionException('This is not a DevoArc BodyCam');
      }
      try {
        await UniversalBle.requestMtu(id, 247); // Android; iOS negotiates by itself
      } catch (_) {}

      final result = Completer<ProvisionResult>();
      sub = UniversalBle.characteristicValueStream(id, BodyCamBle.status, serviceId: BodyCamBle.service).listen((raw) {
        Map<String, dynamic> j;
        try {
          j = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
        } catch (_) {
          return;
        }
        final state = j['state'] as String? ?? '';
        final reason = j['reason'] as String? ?? '';
        switch (state) {
          case 'connecting':
            _step('Camera is joining "${cmd['ssid']}"… (up to 20 s)');
          case 'connected':
            if (!result.isCompleted) {
              result.complete(ProvisionResult(j['ip'] as String? ?? '', j['ssid'] as String? ?? ''));
            }
          case 'forgotten':
            if (!result.isCompleted) result.complete(const ProvisionResult('', ''));
          case 'failed':
          case 'error':
            if (!result.isCompleted) result.completeError(ProvisionException(reason.isEmpty ? state : reason));
        }
      });
      await UniversalBle.subscribeNotifications(id, BodyCamBle.service, BodyCamBle.status);

      _step('Sending encrypted network details…');
      final payload = await encryptCommand(token, cmd);
      await UniversalBle.write(id, BodyCamBle.service, BodyCamBle.cred, payload);
      return await result.future.timeout(
        const Duration(seconds: 40),
        onTimeout: () => throw ProvisionException('No answer from the camera'),
      );
    } finally {
      await sub?.cancel();
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
    }
  }
}
