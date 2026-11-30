import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/command_gate.dart';

/// Sets up the OrbitDrive's own Wi-Fi over the encrypted Bluetooth link: scan (done by the device, so the
/// list shows networks the device can actually hear), credentials, mode. Status comes from the STATUS
/// characteristic ("wifi": {st, mode, ip, rssi, host}).
class DeviceWifiService extends ChangeNotifier {
  final BleManager ble;
  DeviceWifiService(this.ble, {this.gate}) {
    ble.addListener(notifyListeners);
  }

  final CommandGate? gate;
  List<WifiNetwork> networks = [];
  bool scanning = false;
  DateTime? scannedAt;
  Timer? _scanTimeout;

  Map<String, dynamic> get _w => (ble.deviceStatus['wifi'] as Map?)?.cast<String, dynamic>() ?? const {};
  WifiLinkState get state => WifiLinkState.from(_w['st']);
  WifiMode get mode => WifiMode.from(_w['mode'] ?? (ble.deviceConfig['wifi'] as Map?)?['mode']);
  String? get ip => _w['ip'] as String?;
  String? get hostName => _w['host'] as String?;
  int? get rssi => (_w['rssi'] as num?)?.toInt();
  int get lanSessions => (_w['lan'] as num?)?.toInt() ?? 0;
  String get savedSsid => ((ble.deviceConfig['wifi'] as Map?)?['ssid'] as String?) ?? '';
  Map<dynamic, dynamic> get _hs => (ble.deviceConfig['hotspot'] as Map?) ?? const {};
  String get hotspotSsid => (_hs['ssid'] as String?) ?? '';
  bool get hotspotEnabled => (_hs['enabled'] as bool?) ?? false;

  /// true when the device is currently connected through the phone hotspot
  bool get onHotspot => state == WifiLinkState.connected && (_w['net'] as num?)?.toInt() == 1;
  bool get remoteEnabled => ((ble.deviceConfig['lan'] as Map?)?['enabled'] as bool?) ?? false;

  /// Device -> phone "wifi_scan" message (routed here by OrbitSync).
  void onScanResult(Map<String, dynamic> m) {
    networks = WifiNetwork.listFrom(m);
    scanning = false;
    scannedAt = DateTime.now();
    _scanTimeout?.cancel();
    notifyListeners();
  }

  Future<bool> scan() async {
    if (!ble.ready) return false;
    if (gate?.check(OrbitCommand.wifiScan.wire) != null) return false;
    scanning = true;
    notifyListeners();
    final ok = await ble.sendMessage(buildCommand(ble.nextSeq(), OrbitCommand.wifiScan), withResponse: true);
    _scanTimeout?.cancel();
    _scanTimeout = Timer(const Duration(seconds: 12), () {
      scanning = false;
      notifyListeners();
    });
    if (!ok) {
      scanning = false;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> connect(String ssid, String pass, WifiMode mode) async {
    final ok = await ble.writeConfig(DeviceSettings.wifiCfg(ssid: ssid, pass: pass, mode: mode == WifiMode.off ? WifiMode.eco : mode));
    if (ok) await _refreshSoon();
    return ok;
  }

  Future<bool> setHotspot(String ssid, String pass) async {
    final ok = await ble.writeConfig(DeviceSettings.hotspotCfg(ssid: ssid, pass: pass));
    if (ok && mode == WifiMode.off) await ble.writeConfig(DeviceSettings.wifiModeCfg(WifiMode.eco));
    if (ok) await _refreshSoon();
    return ok;
  }

  Future<bool> enableHotspot(bool on) async {
    final ok = await ble.writeConfig(DeviceSettings.hotspotEnableCfg(on));
    if (ok) await _refreshSoon();
    return ok;
  }

  Future<bool> forgetHotspot() async {
    final ok = await ble.writeConfig(DeviceSettings.hotspotCfg(ssid: '', pass: '', enabled: false));
    if (ok) await _refreshSoon();
    return ok;
  }

  Future<bool> setMode(WifiMode m) async {
    final ok = await ble.writeConfig(DeviceSettings.wifiModeCfg(m));
    if (ok) await _refreshSoon();
    return ok;
  }

  Future<bool> forget() async {
    final ok = await ble.writeConfig(DeviceSettings.wifiForgetCfg());
    if (ok) await _refreshSoon();
    return ok;
  }

  Future<void> _refreshSoon() async {
    for (final d in const [1, 3, 6, 10, 16]) {
      unawaited(Future<void>.delayed(Duration(seconds: d), ble.refreshStatus));
    }
  }

  @override
  void dispose() {
    _scanTimeout?.cancel();
    ble.removeListener(notifyListeners);
    super.dispose();
  }
}
