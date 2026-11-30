import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/device/device_link.dart';
import 'ble_protocol.dart';
import 'ble_transport.dart';

enum LinkPhase { idle, connecting, pairing, ready, reconnecting, failed }

/// Hub-wide link status for an OrbitDrive link phase.
LinkStatus linkStatusFor(LinkPhase p) => switch (p) {
  LinkPhase.idle => LinkStatus.disconnected,
  LinkPhase.connecting => LinkStatus.connecting,
  LinkPhase.pairing => LinkStatus.pairing,
  LinkPhase.ready => LinkStatus.connected,
  LinkPhase.reconnecting => LinkStatus.reconnecting,
  LinkPhase.failed => LinkStatus.failed,
};

class LogEntry {
  final DateTime t;
  final String msg;
  LogEntry(this.msg) : t = DateTime.now();
}

/// Connection, pairing, framing and reconnection for one OrbitDrive. All application characteristics are
/// encrypted on the device, so the first encrypted read triggers the OS pairing dialog where the user types the
/// 6-digit code shown on the OrbitDrive.
class BleManager extends ChangeNotifier {
  BleManager(this.transport, {this.isAndroid}) {
    _adapterSub = transport.adapterState.listen((s) {
      status = s;
      notifyListeners();
    }, onError: (Object _) {});
    unawaited(
      transport.currentAdapterState().then((s) {
        status = s;
        if (!_disposed) notifyListeners();
      }),
    );
  }

  final BleTransport transport;

  /// Overridable for tests; defaults to the running platform.
  final bool? isAndroid;

  /// Seconds the pairing loop waits for the user to type the passkey (30 tries × 2 s, as before).
  static const pairingTries = 30;
  static const pairingRetryDelay = Duration(seconds: 2);

  BleAdapterState status = BleAdapterState.unknown;
  LinkPhase phase = LinkPhase.idle;
  String? deviceId, deviceName;
  int mtu = 23;
  int? rssi;
  Map<String, dynamic> fwInfo = {}, deviceStatus = {}, deviceConfig = {};
  DateTime? lastConnected, lastTx, lastRx;
  int txMessages = 0, txErrors = 0, rxMessages = 0, deviceErrors = 0;
  String? lastError;
  final List<LogEntry> log = [];
  void Function(DeviceMessage m)? onDeviceMessage;
  void Function()? onReady;

  StreamSubscription<BleAdapterState>? _adapterSub;
  StreamSubscription<bool>? _connSub;
  final List<StreamSubscription<Object?>> _subs = [];
  final _assembler = FrameAssembler();
  Timer? _rssiTimer, _reconnectTimer;
  int _seq = 0, _backoffS = 2, _attempt = 0;
  bool _userDisconnect = false, _linkUp = false, _disposed = false;
  Future<void> _writeChain = Future.value();

  bool get _android => isAndroid ?? Platform.isAndroid;

  void _log(String m) {
    log.insert(0, LogEntry(m));
    if (log.length > 60) log.removeLast();
    debugPrint('[orbitdrive.ble] $m');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  int nextSeq() => _seq = (_seq + 1) & 0xFFFF;

  // ------------------------------------------------------------------ connect / disconnect
  void connect(String id, String name) {
    _userDisconnect = false;
    _reconnectTimer?.cancel();
    final previous = deviceId;
    final attempt = ++_attempt;
    deviceId = id;
    deviceName = name;
    phase = phase == LinkPhase.reconnecting ? LinkPhase.reconnecting : LinkPhase.connecting;
    lastError = null;
    _log('connecting to $name');
    _notify();
    unawaited(() async {
      await _teardown(previous);
      if (attempt != _attempt) return;
      _connSub = transport.connectionChanges(id).listen((connected) {
        if (!connected && attempt == _attempt) _onLinkLost();
      }, onError: (Object _) {});
      try {
        await transport.connect(id, timeout: const Duration(seconds: 15));
      } catch (e) {
        if (attempt != _attempt) return;
        _log('connect error: $e');
        lastError = 'Could not connect: $e';
        _scheduleReconnect();
        return;
      }
      if (attempt != _attempt) return;
      _backoffS = 2;
      lastConnected = DateTime.now();
      _linkUp = true;
      _log('connected');
      _notify();
      await _setup(attempt);
    }());
  }

  /// User-initiated disconnect: stops reconnecting.
  Future<void> disconnect() async {
    _userDisconnect = true;
    _attempt++;
    _reconnectTimer?.cancel();
    await _teardown(deviceId);
    phase = LinkPhase.idle;
    _notify();
  }

  /// Disconnects and forgets the current target (device removed from the hub).
  Future<void> forget() async {
    await disconnect();
    deviceId = null;
    deviceName = null;
    fwInfo = {};
    deviceStatus = {};
    deviceConfig = {};
    rssi = null;
    _notify();
  }

  void _onLinkLost() {
    if (!_linkUp) return; // a failed attempt is handled by connect()'s error path
    _linkUp = false;
    _log('disconnected');
    _rssiTimer?.cancel();
    if (!_userDisconnect) {
      _scheduleReconnect();
    } else {
      phase = LinkPhase.idle;
    }
    _notify();
  }

  /// Cancels every subscription and timer and drops the BLE link.
  Future<void> _teardown(String? id) async {
    _rssiTimer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _connSub?.cancel();
    _connSub = null;
    mtu = 23;
    final wasUp = _linkUp;
    _linkUp = false;
    if (id != null && (wasUp || phase != LinkPhase.idle)) {
      try {
        await transport.disconnect(id);
      } catch (_) {
        /* already gone */
      }
    }
  }

  void _scheduleReconnect() {
    if (_userDisconnect || deviceId == null || _disposed) return;
    final id = deviceId!;
    _attempt++;
    unawaited(_teardown(id));
    phase = LinkPhase.reconnecting;
    final wait = _backoffS;
    _backoffS = min(_backoffS * 2, 30);
    _log('reconnecting in ${wait}s');
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: wait), () => connect(id, deviceName ?? 'OrbitDrive'));
    _notify();
  }

  Future<void> _setup(int attempt) async {
    final id = deviceId!;
    try {
      await transport.discoverServices(id);
      if (_android) {
        mtu = await transport.requestMtu(id, 247); // iOS negotiates automatically
      } else {
        mtu = 185;
      }
      _log('MTU $mtu');
      // open characteristic first (no pairing needed)
      fwInfo = _json(await transport.read(id, OrbitUuids.service, OrbitUuids.fwInfo));
      // encrypted read -> OS pairing dialog on first use; retry while the user types the code
      phase = LinkPhase.pairing;
      _notify();
      List<int>? cfg;
      for (var i = 0; i < pairingTries && cfg == null; i++) {
        if (attempt != _attempt) return;
        try {
          cfg = await transport.read(id, OrbitUuids.service, OrbitUuids.config);
        } catch (e) {
          if (i == 0) _log('waiting for pairing: enter the code shown on OrbitDrive');
          await Future<void>.delayed(pairingRetryDelay);
        }
      }
      if (attempt != _attempt) return;
      if (cfg == null) throw Exception('pairing not completed');
      deviceConfig = _json(cfg);
      _subs.add(
        transport.notifications(id, OrbitUuids.service, OrbitUuids.tx).listen(_onTxFrame, onError: (Object e) => _log('tx sub: $e')),
      );
      _subs.add(
        transport.notifications(id, OrbitUuids.service, OrbitUuids.status).listen((v) {
          deviceStatus = _json(v);
          _notify();
        }, onError: (Object e) => _log('status sub: $e')),
      );
      _rssiTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
        try {
          rssi = await transport.readRssi(id);
          _notify();
        } catch (_) {}
      });
      phase = LinkPhase.ready;
      _log('ready (fw ${fwInfo['fw']}, protocol ${fwInfo['proto']})');
      if (fwInfo['proto'] != kProtocolVersion) _log('WARNING: device protocol ${fwInfo['proto']} != app $kProtocolVersion');
      _notify();
      onReady?.call();
    } catch (e) {
      if (attempt != _attempt) return;
      _log('setup failed: $e');
      lastError = '$e'.contains('pairing') ? 'Pairing was not completed' : 'Setup failed: $e';
      phase = LinkPhase.failed;
      _notify();
      _scheduleReconnect();
    }
  }

  Map<String, dynamic> _json(List<int> v) {
    try {
      final d = jsonDecode(utf8.decode(v));
      return d is Map<String, dynamic> ? d : {};
    } catch (_) {
      return {};
    }
  }

  void _onTxFrame(List<int> frame) {
    final msg = _assembler.feed(frame);
    if (msg == null) return;
    lastRx = DateTime.now();
    rxMessages++;
    final m = DeviceMessage.parse(msg);
    if (m.type == DeviceMessageType.error) {
      deviceErrors++;
      _log('device rejected seq ${m.seq}: ${m.errorCode}');
    }
    onDeviceMessage?.call(m);
    _notify();
  }

  // ------------------------------------------------------------------ sending
  bool get ready => phase == LinkPhase.ready && deviceId != null;

  /// Frames and writes one JSON message to RX. Writes are serialised so frames never interleave.
  Future<bool> sendMessage(String json, {bool withResponse = false}) {
    if (!ready) return Future.value(false);
    final id = deviceId!;
    final frames = encodeFrames(json, _seq & 0xFF, mtu - 3);
    final c = Completer<bool>();
    _writeChain = _writeChain.then((_) async {
      try {
        for (final f in frames) {
          await transport.write(id, OrbitUuids.service, OrbitUuids.rx, f, withResponse: withResponse);
        }
        txMessages++;
        lastTx = DateTime.now();
        c.complete(true);
      } catch (e) {
        txErrors++;
        _log('write failed: $e');
        c.complete(false);
      }
    });
    return c.future;
  }

  /// CONFIG characteristic: one unframed "cfg" JSON (device validates and replies ack/err on TX).
  Future<bool> writeConfig(Map<String, Object?> cfg) async {
    if (!ready) return false;
    final id = deviceId!;
    try {
      await transport.write(
        id,
        OrbitUuids.service,
        OrbitUuids.config,
        Uint8List.fromList(utf8.encode(jsonEncode(cfg))),
        withResponse: true,
      );
      deviceConfig = _json(await transport.read(id, OrbitUuids.service, OrbitUuids.config));
      _notify();
      return true;
    } catch (e) {
      _log('config write failed: $e');
      return false;
    }
  }

  Future<void> refreshStatus() async {
    if (!ready) return;
    try {
      deviceStatus = _json(await transport.read(deviceId!, OrbitUuids.service, OrbitUuids.status));
      _notify();
    } catch (e) {
      _log('status read failed: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _userDisconnect = true;
    _attempt++;
    _reconnectTimer?.cancel();
    unawaited(_adapterSub?.cancel());
    unawaited(_teardown(deviceId));
    super.dispose();
  }
}
