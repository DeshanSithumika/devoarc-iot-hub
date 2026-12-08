import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/device/device_link.dart';
import '../../orbitdrive/data/ble_transport.dart';
import 'butterfly_protocol.dart';

/// Last known link status per registered butterfly, for the Core device lists. Published by a live
/// [ButterflyLink] only, so watching it never opens a Bluetooth connection.
class ButterflyStatusHub {
  ButterflyStatusHub._();
  static final instance = ButterflyStatusHub._();

  final Map<String, LinkStatus> _current = {};
  final _changes = StreamController<(String, LinkStatus)>.broadcast();

  void publish(String deviceId, LinkStatus s) {
    if (_current[deviceId] == s) return;
    _current[deviceId] = s;
    _changes.add((deviceId, s));
  }

  void forget(String deviceId) => publish(deviceId, LinkStatus.disconnected);

  Stream<LinkStatus> watch(String deviceId) async* {
    yield _current[deviceId] ?? LinkStatus.disconnected;
    yield* _changes.stream.where((e) => e.$1 == deviceId).map((e) => e.$2);
  }
}

/// Bluetooth link to one butterfly while its control screen is open: connects, streams the pilot's
/// [control] every [period], decodes status notifications and reconnects after drop-outs.
///
/// Safety lives mostly in the firmware: it glides when frames stop for 400 ms, switches the wings
/// off after 2.5 s, only arms at zero throttle, and lets the radio remote override the phone.
class ButterflyLink extends ChangeNotifier {
  ButterflyLink({
    required this.transport,
    required this.bleId,
    this.deviceId,
    this.period = kControlPeriod,
    this.reconnectDelay = const Duration(seconds: 2),
    this.connectTimeout = const Duration(seconds: 12),
  });

  final BleTransport transport;

  /// Bluetooth identifier used to connect (the registered device's hardware id).
  final String bleId;

  /// Registered device id, for [ButterflyStatusHub]. Null during pairing.
  final String? deviceId;
  final Duration period;
  final Duration reconnectDelay;
  final Duration connectTimeout;

  /// The butterfly switches its wings off after this long without frames; the phone must then arm
  /// again at zero throttle, so the app drops its own ARM request too.
  static const wingsOffAfter = Duration(milliseconds: 2500);

  LinkStatus _status = LinkStatus.disconnected;
  LinkStatus get status => _status;

  ButterflyStatus? telemetry;
  DateTime? telemetryAt;
  String? error;
  int writeFailures = 0;

  ButterflyControl _control = ButterflyControl.idle;
  ButterflyControl get control => _control;

  bool _wanted = false, _busy = false, _writing = false, _disposed = false;
  int _seq = 0;
  DateTime? _lostAt;
  Timer? _tx, _reconnect;
  StreamSubscription<bool>? _conn;
  StreamSubscription<Uint8List>? _notify;

  bool get isConnected => _status == LinkStatus.connected;

  /// Updates what the pilot asks for; sent with the next frame.
  set control(ButterflyControl c) {
    if (c == _control) return;
    _control = c;
    _notify_();
  }

  /// Throttle to zero and disarm: the wings stop and the servos relax.
  void stop() => control = ButterflyControl.idle;

  Future<void> connect() async {
    _wanted = true;
    _reconnect?.cancel();
    if (_busy || isConnected) return;
    _busy = true;
    _setStatus(_lostAt == null ? LinkStatus.connecting : LinkStatus.reconnecting);
    try {
      await transport.connect(bleId, timeout: connectTimeout);
      if (!_wanted) {
        await transport.disconnect(bleId);
        return;
      }
      await _conn?.cancel();
      _conn = transport.connectionChanges(bleId).listen((up) {
        if (!up) _onLost('Bluetooth link dropped');
      });
      await transport.discoverServices(bleId);
      await _notify?.cancel();
      _notify = transport.notifications(bleId, ButterflyUuids.service, ButterflyUuids.status).listen(
        _onStatus,
        onError: (Object _) {},
      );
      try {
        _onStatus(await transport.read(bleId, ButterflyUuids.service, ButterflyUuids.status));
      } catch (_) {
        // Notifications follow within 200 ms anyway.
      }
      final lost = _lostAt;
      if (lost != null && DateTime.now().difference(lost) >= wingsOffAfter) {
        _control = _control.copyWith(armed: false);
      }
      _lostAt = null;
      error = null;
      _setStatus(LinkStatus.connected);
      _startTx();
    } catch (e) {
      error = e is DeviceLinkException ? e.message : 'Could not connect to the butterfly';
      _lostAt ??= DateTime.now();
      _setStatus(LinkStatus.reconnecting);
      _scheduleReconnect();
    } finally {
      _busy = false;
    }
  }

  /// Stops sending and disconnects. If the butterfly is flying it glides, then switches its wings off.
  Future<void> disconnect() async {
    _wanted = false;
    _reconnect?.cancel();
    _tx?.cancel();
    await _conn?.cancel();
    await _notify?.cancel();
    _conn = null;
    _notify = null;
    try {
      await transport.disconnect(bleId);
    } catch (_) {}
    _setStatus(LinkStatus.disconnected);
  }

  void _onLost(String why) {
    if (!isConnected) return;
    _tx?.cancel();
    _lostAt = DateTime.now();
    error = why;
    _setStatus(LinkStatus.reconnecting);
    unawaited(_notify?.cancel());
    _notify = null;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_wanted || _disposed) return;
    _reconnect?.cancel();
    _reconnect = Timer(reconnectDelay, () => unawaited(connect()));
  }

  void _startTx() {
    _tx?.cancel();
    _send();
    _tx = Timer.periodic(period, (_) => _send());
  }

  Future<void> _send() async {
    if (_writing || !isConnected) return;
    _writing = true;
    try {
      await transport.write(bleId, ButterflyUuids.service, ButterflyUuids.control, _control.encode(_seq++), withResponse: false);
    } catch (_) {
      writeFailures++;
    } finally {
      _writing = false;
    }
  }

  void _onStatus(Uint8List bytes) {
    final s = ButterflyStatus.decode(bytes);
    if (s == null) return;
    telemetry = s;
    telemetryAt = DateTime.now();
    _notify_();
  }

  void _setStatus(LinkStatus s) {
    if (_status == s) return;
    _status = s;
    final id = deviceId;
    if (id != null) ButterflyStatusHub.instance.publish(id, s);
    _notify_();
  }

  void _notify_() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(disconnect());
    super.dispose();
  }
}
