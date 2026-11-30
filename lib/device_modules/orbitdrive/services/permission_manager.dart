import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/native_bridge.dart';

/// Every permission / system switch OrbitDrive depends on, in one place, so all screens show the same state.
/// Each permission is requested only when the user taps its button (no bulk prompts on start-up).
class PermissionManager extends ChangeNotifier {
  bool bluetooth = false, location = false, locationService = false, postNotifications = false;
  bool notificationAccess = false, listenerConnected = false, batteryUnrestricted = false;
  bool locationPermanentlyDenied = false, bluetoothPermanentlyDenied = false;
  bool loaded = false;

  /// Android 11 and lower: BLE scanning needs location permission (no BLUETOOTH_SCAN permission yet).
  Future<bool> get _legacyBle async => Platform.isAndroid && await NativeBridge.sdkInt() < 31;

  Future<void> refresh() async {
    bluetooth = await bluetoothGranted();
    final lp = await Geolocator.checkPermission();
    location = lp == LocationPermission.always || lp == LocationPermission.whileInUse;
    locationPermanentlyDenied = lp == LocationPermission.deniedForever;
    locationService = await Geolocator.isLocationServiceEnabled();
    postNotifications = await postNotificationsGranted();
    notificationAccess = await NativeBridge.isNotificationAccessGranted();
    listenerConnected = await NativeBridge.isListenerConnected();
    batteryUnrestricted = !Platform.isAndroid || await Permission.ignoreBatteryOptimizations.isGranted;
    loaded = true;
    notifyListeners();
  }

  // ------------------------------------------------------------------ Bluetooth
  Future<bool> bluetoothGranted() async {
    if (!Platform.isAndroid) return true; // iOS asks by itself on first Bluetooth use
    if (await _legacyBle) return await Permission.locationWhenInUse.isGranted;
    return await Permission.bluetoothScan.isGranted && await Permission.bluetoothConnect.isGranted;
  }

  Future<bool> requestBluetooth() async {
    if (!Platform.isAndroid) return true;
    final perms = await _legacyBle ? [Permission.locationWhenInUse] : [Permission.bluetoothScan, Permission.bluetoothConnect];
    final r = await perms.request();
    bluetoothPermanentlyDenied = r.values.any((s) => s.isPermanentlyDenied);
    if (bluetoothPermanentlyDenied) await openAppSettings();
    await refresh();
    return bluetooth;
  }

  // ------------------------------------------------------------------ Location
  Future<bool> locationGranted() async {
    final p = await Geolocator.checkPermission();
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  }

  /// Requests "while in use" location. Opens app settings when the user blocked it earlier.
  Future<bool> requestLocation() async {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.deniedForever) await Geolocator.openAppSettings();
    await refresh();
    return location;
  }

  Future<void> openLocationSettings() async {
    await Geolocator.openLocationSettings();
  }

  // ------------------------------------------------------------------ Android notifications
  /// Android 13+: needed to show the "OrbitDrive is running" notification that keeps GPS going in the background.
  Future<bool> postNotificationsGranted() async => !Platform.isAndroid || await Permission.notification.isGranted;
  Future<bool> requestPostNotifications() async {
    if (!Platform.isAndroid) return true;
    final s = await Permission.notification.request();
    if (s.isPermanentlyDenied) await openAppSettings();
    await refresh();
    return postNotifications;
  }

  /// Notification-listener access (media + notification forwarding). Granted in system settings only.
  Future<bool> notificationAccessGranted() => NativeBridge.isNotificationAccessGranted();
  Future<void> openNotificationAccess() => NativeBridge.openNotificationAccessSettings();

  // ------------------------------------------------------------------ battery
  Future<bool> requestBatteryUnrestricted() async {
    if (!Platform.isAndroid) return true;
    await Permission.ignoreBatteryOptimizations.request();
    await refresh();
    return batteryUnrestricted;
  }

  /// What still blocks a feature, for the dashboard checklist.
  bool get speedReady => location && locationService;
  bool get notificationsReady => !Platform.isAndroid || (notificationAccess && listenerConnected);
}
