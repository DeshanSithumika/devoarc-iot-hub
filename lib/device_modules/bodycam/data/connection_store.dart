import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/devices/data/device_repository.dart';

/// How the app reaches one camera.
///   * Camera's own Wi-Fi (AP): phone joins "DevoArc-BodyCam-XXXX", camera at 192.168.4.1.
///   * Shared network (STA): camera joined the phone's hotspot or a home router via
///     Bluetooth setup; address learned from setup / status, or devoarc-bodycam.local.
class DeviceConnection {
  final String host; // address currently in use
  final String token;
  final String apSsid; // camera's own Wi-Fi (from the QR sticker)
  final String apPassword;
  final String staIp; // last known address on the shared network

  const DeviceConnection({required this.host, required this.token, this.apSsid = '', this.apPassword = '', this.staIp = ''});

  static const apHost = '192.168.4.1';
  static const mdnsHost = 'devoarc-bodycam.local';

  bool get onCameraWifi => host == apHost;

  /// Addresses to try, most likely first.
  List<String> get candidates => {host, if (staIp.isNotEmpty) staIp, mdnsHost, apHost}.toList();

  DeviceConnection copyWith({String? host, String? token, String? apSsid, String? apPassword, String? staIp}) => DeviceConnection(
    host: host ?? this.host,
    token: token ?? this.token,
    apSsid: apSsid ?? this.apSsid,
    apPassword: apPassword ?? this.apPassword,
    staIp: staIp ?? this.staIp,
  );
}

/// Persists a camera's connection. Secrets (API token, camera Wi-Fi password) go to secure
/// storage through the device repository; only non-secret addressing goes to SharedPreferences,
/// under `bodycam.<deviceId>.`.
class BodyCamConnectionStore {
  BodyCamConnectionStore(this._devices);
  final DeviceRepository _devices;

  static const secretToken = 'token';
  static const secretApPassword = 'apPassword';

  static String prefKey(String deviceId, String name) => 'bodycam.$deviceId.$name';

  Future<DeviceConnection> load(String deviceId, {required String apSsid}) async {
    final p = await SharedPreferences.getInstance();
    return DeviceConnection(
      host: p.getString(prefKey(deviceId, 'host')) ?? DeviceConnection.apHost,
      token: await _devices.readSecret(deviceId, secretToken) ?? '',
      apSsid: apSsid,
      apPassword: await _devices.readSecret(deviceId, secretApPassword) ?? '',
      staIp: p.getString(prefKey(deviceId, 'staIp')) ?? '',
    );
  }

  Future<void> save(String deviceId, DeviceConnection c) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(prefKey(deviceId, 'host'), c.host.trim());
    await p.setString(prefKey(deviceId, 'staIp'), c.staIp);
    await _devices.writeSecret(deviceId, secretToken, c.token.trim());
    await _devices.writeSecret(deviceId, secretApPassword, c.apPassword);
  }

  /// Removes the non-secret prefs. Secrets are deleted by DeviceRepository.remove.
  static Future<void> clear(String deviceId) async {
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().where((k) => k.startsWith('bodycam.$deviceId.')).toList()) {
      await p.remove(k);
    }
  }
}

/// Native helpers (MainActivity.kt / AppDelegate.swift, channel `devoarc/network`).
class NetworkBinder {
  static const _ch = MethodChannel('devoarc/network');

  /// Joins the camera's own Wi-Fi from inside the app.
  /// Android 10+: system "connect to device" dialog, traffic bound to that network.
  /// iOS: system "join network" prompt (NEHotspotConfiguration).
  /// Returns false if the user declined or the platform can't do it (join manually then).
  static Future<bool> joinWifi(String ssid, String password) async {
    try {
      return await _ch.invokeMethod<bool>('joinWifi', {'ssid': ssid, 'password': password}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Android: the camera's AP has no internet, so traffic to 192.168.4.1 must be bound to
  /// Wi-Fi explicitly; for a shared network (hotspot / router) normal routing is used.
  static Future<void> routeFor(String host) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<Object?>('route', {'cameraWifi': host == DeviceConnection.apHost});
    } on PlatformException {
      // best effort
    } on MissingPluginException {
      // best effort
    }
  }

  /// Releases the Android process binding to the camera AP. `route(cameraWifi: true)` calls
  /// bindProcessToNetwork, which binds the WHOLE hub process to a Wi-Fi network without internet;
  /// in the combined app that would break other modules (OrbitDrive weather/LAN) and cloud calls.
  /// So the binding is held only while a BodyCam screen is open and released here when the
  /// controller is disposed or the device/module is removed.
  static Future<void> release() async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<Object?>('route', {'cameraWifi': false});
    } on PlatformException {
      // best effort
    } on MissingPluginException {
      // best effort
    }
  }
}
