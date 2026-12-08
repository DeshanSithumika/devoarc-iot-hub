import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../orbitdrive/data/ble_transport.dart';
import '../orbitdrive/data/native_bridge.dart';

/// Bluetooth stack used by the butterfly module; tests override it with a fake.
final butterflyTransportProvider = Provider<BleTransport>((ref) => UniversalBleTransport());

final butterflyPermissionsProvider = Provider<ButterflyPermissions>((ref) => const ButterflyPermissions());

/// Android runtime permissions for scanning and connecting. iOS asks by itself on first use.
class ButterflyPermissions {
  const ButterflyPermissions();

  /// Android 11 and lower: BLE scanning needs location (there is no BLUETOOTH_SCAN permission yet).
  Future<List<Permission>> _needed() async => await NativeBridge.sdkInt() < 31
      ? [Permission.locationWhenInUse]
      : [Permission.bluetoothScan, Permission.bluetoothConnect];

  Future<bool> granted() async {
    if (!Platform.isAndroid) return true;
    for (final p in await _needed()) {
      if (!await p.isGranted) return false;
    }
    return true;
  }

  /// Asks for whatever is missing; opens the app's settings page if the user blocked it before.
  Future<bool> request() async {
    if (!Platform.isAndroid) return true;
    final r = await (await _needed()).request();
    if (r.values.any((s) => s.isPermanentlyDenied)) await openAppSettings();
    return r.values.every((s) => s.isGranted);
  }
}
