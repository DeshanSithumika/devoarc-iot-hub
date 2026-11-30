import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

/// Bluetooth adapter state as seen by the OrbitDrive module.
enum BleAdapterState { unknown, unsupported, unauthorized, poweredOff, ready }

/// One advertisement seen while scanning.
class BleScanResult {
  const BleScanResult({required this.id, required this.name, required this.rssi});
  final String id;
  final String name;
  final int rssi;
}

/// The BLE operations the OrbitDrive link needs. [UniversalBleTransport] is the real adapter;
/// tests use a fake. Keeps hardware communication independent of Flutter UI.
abstract interface class BleTransport {
  Stream<BleAdapterState> get adapterState;
  Future<BleAdapterState> currentAdapterState();

  Stream<BleScanResult> get scanResults;
  Future<void> startScan(String serviceUuid);
  Future<void> stopScan();

  /// Completes when connected; throws on failure or timeout.
  Future<void> connect(String id, {required Duration timeout});
  Future<void> disconnect(String id);

  /// Emits false when an established link drops.
  Stream<bool> connectionChanges(String id);

  Future<void> discoverServices(String id);
  Future<int> requestMtu(String id, int mtu);
  Future<Uint8List> read(String id, String service, String characteristic);
  Future<void> write(String id, String service, String characteristic, Uint8List value, {required bool withResponse});

  /// Subscribes to notifications; cancelling the stream subscription does not unsubscribe on the
  /// device (the link teardown does).
  Stream<Uint8List> notifications(String id, String service, String characteristic);
  Future<int> readRssi(String id);
}

class UniversalBleTransport implements BleTransport {
  static BleAdapterState _map(AvailabilityState s) => switch (s) {
    AvailabilityState.poweredOn => BleAdapterState.ready,
    AvailabilityState.poweredOff => BleAdapterState.poweredOff,
    AvailabilityState.unauthorized => BleAdapterState.unauthorized,
    AvailabilityState.unsupported => BleAdapterState.unsupported,
    _ => BleAdapterState.unknown,
  };

  @override
  Stream<BleAdapterState> get adapterState => UniversalBle.availabilityStream.map(_map);

  @override
  Future<BleAdapterState> currentAdapterState() async {
    try {
      return _map(await UniversalBle.getBluetoothAvailabilityState());
    } catch (_) {
      return BleAdapterState.unknown;
    }
  }

  @override
  Stream<BleScanResult> get scanResults =>
      UniversalBle.scanStream.map((d) => BleScanResult(id: d.deviceId, name: d.name ?? d.rawName ?? '', rssi: d.rssi ?? -100));

  @override
  Future<void> startScan(String serviceUuid) => UniversalBle.startScan(scanFilter: ScanFilter(withServices: [serviceUuid]));

  @override
  Future<void> stopScan() => UniversalBle.stopScan();

  @override
  Future<void> connect(String id, {required Duration timeout}) => UniversalBle.connect(id, timeout: timeout);

  @override
  Future<void> disconnect(String id) => UniversalBle.disconnect(id);

  @override
  Stream<bool> connectionChanges(String id) => UniversalBle.connectionStream(id);

  @override
  Future<void> discoverServices(String id) async {
    await UniversalBle.discoverServices(id);
  }

  @override
  Future<int> requestMtu(String id, int mtu) => UniversalBle.requestMtu(id, mtu);

  @override
  Future<Uint8List> read(String id, String service, String characteristic) => UniversalBle.read(id, service, characteristic);

  @override
  Future<void> write(String id, String service, String characteristic, Uint8List value, {required bool withResponse}) =>
      UniversalBle.write(id, service, characteristic, value, withoutResponse: !withResponse);

  @override
  Stream<Uint8List> notifications(String id, String service, String characteristic) {
    late StreamController<Uint8List> c;
    StreamSubscription<Uint8List>? sub;
    c = StreamController<Uint8List>(
      onListen: () {
        sub = UniversalBle.characteristicValueStream(id, characteristic, serviceId: service).listen(c.add, onError: c.addError);
        UniversalBle.subscribeNotifications(id, service, characteristic).catchError(c.addError);
      },
      onCancel: () async {
        await sub?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  @override
  Future<int> readRssi(String id) => UniversalBle.readRssi(id);
}
