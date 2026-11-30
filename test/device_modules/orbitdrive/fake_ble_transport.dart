import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_transport.dart';

/// Software stand-in for the BLE stack (no radio). Simulates an OrbitDrive that needs pairing:
/// the CONFIG read fails [pairingFailures] times before succeeding.
class FakeBleTransport implements BleTransport {
  FakeBleTransport({this.pairingFailures = 0, this.connectError});

  int pairingFailures;
  Object? connectError;
  final writes = <(String, Uint8List, bool)>[];
  final connectCalls = <String>[];
  final disconnectCalls = <String>[];
  final _conn = StreamController<bool>.broadcast();
  final _scan = StreamController<BleScanResult>.broadcast();
  final _notify = <String, StreamController<Uint8List>>{};
  bool scanning = false;

  Map<String, Object?> fwInfo = {'v': 1, 'fw': '1.2.3', 'proto': kProtocolVersion, 'board': 'ESP32-C3 + GC9A01'};
  Map<String, Object?> config = {'brightness': 80, 'unit': 'kmh'};

  void dropLink() => _conn.add(false);
  void advertise(BleScanResult r) => _scan.add(r);
  void notifyTx(Uint8List frame) => _notify[OrbitUuids.tx]?.add(frame);

  @override
  Stream<BleAdapterState> get adapterState => const Stream.empty();
  @override
  Future<BleAdapterState> currentAdapterState() async => BleAdapterState.ready;
  @override
  Stream<BleScanResult> get scanResults => _scan.stream;
  @override
  Future<void> startScan(String serviceUuid) async => scanning = true;
  @override
  Future<void> stopScan() async => scanning = false;

  @override
  Future<void> connect(String id, {required Duration timeout}) async {
    connectCalls.add(id);
    if (connectError != null) throw connectError!;
  }

  @override
  Future<void> disconnect(String id) async => disconnectCalls.add(id);
  @override
  Stream<bool> connectionChanges(String id) => _conn.stream;
  @override
  Future<void> discoverServices(String id) async {}
  @override
  Future<int> requestMtu(String id, int mtu) async => mtu;

  @override
  Future<Uint8List> read(String id, String service, String characteristic) async {
    if (characteristic == OrbitUuids.fwInfo) return Uint8List.fromList(utf8.encode(jsonEncode(fwInfo)));
    if (characteristic == OrbitUuids.config) {
      if (pairingFailures > 0) {
        pairingFailures--;
        throw Exception('insufficient encryption');
      }
      return Uint8List.fromList(utf8.encode(jsonEncode(config)));
    }
    return Uint8List.fromList(utf8.encode('{}'));
  }

  @override
  Future<void> write(String id, String service, String characteristic, Uint8List value, {required bool withResponse}) async =>
      writes.add((characteristic, value, withResponse));

  @override
  Stream<Uint8List> notifications(String id, String service, String characteristic) =>
      (_notify[characteristic] ??= StreamController<Uint8List>.broadcast()).stream;

  @override
  Future<int> readRssi(String id) async => -55;
}
