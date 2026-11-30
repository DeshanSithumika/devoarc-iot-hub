import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ble_protocol.dart';
import 'ble_transport.dart';

/// Scans for OrbitDrive devices (filtered by the OrbitDrive service UUID).
class DeviceDiscovery extends ChangeNotifier {
  DeviceDiscovery(this.transport);
  final BleTransport transport;

  final Map<String, BleScanResult> devices = {};
  StreamSubscription<BleScanResult>? _sub;
  Timer? _stopTimer;
  bool _disposed = false;
  bool get scanning => _sub != null;
  String? error;

  Future<void> start({Duration timeout = const Duration(seconds: 15)}) async {
    await stop();
    devices.clear();
    error = null;
    _sub = transport.scanResults.listen(
      (d) {
        devices[d.id] = d;
        _notify();
      },
      onError: (Object e) {
        error = '$e';
        unawaited(stop());
      },
    );
    try {
      await transport.startScan(OrbitUuids.service);
    } catch (e) {
      error = 'Could not scan: $e';
      await stop();
      return;
    }
    _stopTimer = Timer(timeout, () => unawaited(stop()));
    _notify();
  }

  Future<void> stop() async {
    _stopTimer?.cancel();
    final wasScanning = _sub != null;
    await _sub?.cancel();
    _sub = null;
    if (wasScanning) {
      try {
        await transport.stopScan();
      } catch (_) {}
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  List<BleScanResult> get sorted => devices.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));

  @override
  void dispose() {
    _disposed = true;
    _stopTimer?.cancel();
    unawaited(_sub?.cancel());
    super.dispose();
  }
}
