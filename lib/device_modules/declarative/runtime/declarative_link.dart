import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/device/device_link.dart';
import '../../orbitdrive/data/ble_transport.dart';
import '../spec/expr.dart';
import '../spec/frame_codec.dart';
import '../spec/runtime_spec.dart';

/// Last known link status per registered device of any declarative module, for the Core device
/// lists. Published by a live [DeclarativeLink] only, so watching it never opens a connection.
class DeclarativeStatusHub {
  DeclarativeStatusHub._();
  static final instance = DeclarativeStatusHub._();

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

/// Bluetooth link to one device of a declarative module, driven entirely by its [RuntimeSpec]:
/// connects, keeps the module's state variables, writes its output frames (periodically or on
/// change), decodes its input frames and reconnects after drop-outs.
class DeclarativeLink extends ChangeNotifier {
  DeclarativeLink({required this.spec, required this.transport, required this.bleId, this.deviceId})
    : _state = {for (final v in spec.state.values) v.name: v.initial};

  final RuntimeSpec spec;
  final BleTransport transport;
  final String bleId;

  /// Registered device id, for [DeclarativeStatusHub]. Null during pairing.
  final String? deviceId;

  LinkStatus _status = LinkStatus.disconnected;
  LinkStatus get status => _status;
  bool get isConnected => _status == LinkStatus.connected;

  final Map<String, Object?> _state;
  final Map<String, Object?> _device = {};
  DateTime? deviceDataAt;
  String? error;
  int writeFailures = 0;

  bool _wanted = false, _busy = false, _disposed = false;
  int _seq = 0;
  DateTime? _lostAt;
  final List<Timer> _tx = [];
  final Set<OutputFrame> _writing = {};
  Timer? _reconnect;
  StreamSubscription<bool>? _conn;
  final List<StreamSubscription<Uint8List>> _subs = [];

  /// Value of a state variable, decoded device field or `link.*` name; null when unknown.
  Object? lookup(String name) {
    if (_state.containsKey(name)) return _state[name];
    if (name == 'link.connected') return isConnected;
    if (name == 'link.status') return _status.name;
    return _device[name];
  }

  Object? eval(Expr e) => e.eval(lookup);
  bool test(Expr? e, {bool orElse = true}) => e == null ? orElse : truthy(eval(e));

  /// Sets state variables (coerced to their declared type and range) and sends on-change frames.
  void set(Map<String, Object?> values) {
    var changed = false;
    for (final e in values.entries) {
      final v = spec.state[e.key];
      if (v == null) continue;
      final c = v.coerce(e.value);
      if (_state[e.key] != c) {
        _state[e.key] = c;
        changed = true;
      }
    }
    if (!changed) return;
    if (isConnected) {
      for (final f in spec.outputs.where((f) => f.periodMs == null)) {
        unawaited(_send(f));
      }
    }
    _notify();
  }

  /// Runs a button's actions; every `to` is evaluated against the state before any is applied.
  void run(List<(String, Expr)> actions) => set({for (final (name, to) in actions) name: eval(to)});

  Future<void> connect() async {
    _wanted = true;
    _reconnect?.cancel();
    if (_busy || isConnected) return;
    _busy = true;
    _setStatus(_lostAt == null ? LinkStatus.connecting : LinkStatus.reconnecting);
    try {
      await transport.connect(bleId, timeout: Duration(milliseconds: spec.transport.connectTimeoutMs));
      if (!_wanted) {
        await transport.disconnect(bleId);
        return;
      }
      await _conn?.cancel();
      _conn = transport.connectionChanges(bleId).listen((up) {
        if (!up) _onLost('Bluetooth link dropped');
      });
      await transport.discoverServices(bleId);
      await _cancelSubs();
      for (final f in spec.inputs) {
        if (f.notify) {
          _subs.add(
            transport.notifications(bleId, spec.transport.service, f.characteristic).listen((b) => _onFrame(f, b), onError: (Object _) {}),
          );
        }
      }
      for (final f in spec.inputs.where((f) => f.read)) {
        try {
          _onFrame(f, await transport.read(bleId, spec.transport.service, f.characteristic));
        } catch (_) {
          // A notification follows; a failed first read is not fatal.
        }
      }
      final lost = _lostAt;
      if (lost != null) {
        final ms = DateTime.now().difference(lost).inMilliseconds;
        for (final r in spec.onReconnect.where((r) => ms >= r.lostMs)) {
          run([for (final e in r.set.entries) (e.key, e.value)]);
        }
      }
      _lostAt = null;
      error = null;
      _setStatus(LinkStatus.connected);
      _startTx();
    } catch (e) {
      error = e is DeviceLinkException ? e.message : 'Could not connect';
      _lostAt ??= DateTime.now();
      _setStatus(LinkStatus.reconnecting);
      _scheduleReconnect();
    } finally {
      _busy = false;
    }
  }

  /// Stops sending and disconnects (the device's own failsafe takes over).
  Future<void> disconnect() async {
    _wanted = false;
    _reconnect?.cancel();
    _stopTx();
    await _conn?.cancel();
    _conn = null;
    await _cancelSubs();
    try {
      await transport.disconnect(bleId);
    } catch (_) {}
    _setStatus(LinkStatus.disconnected);
  }

  Future<void> _cancelSubs() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }

  void _onLost(String why) {
    if (!isConnected) return;
    _stopTx();
    _lostAt = DateTime.now();
    error = why;
    _setStatus(LinkStatus.reconnecting);
    unawaited(_cancelSubs());
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_wanted || _disposed) return;
    _reconnect?.cancel();
    _reconnect = Timer(Duration(milliseconds: spec.transport.reconnectDelayMs), () => unawaited(connect()));
  }

  void _startTx() {
    _stopTx();
    for (final f in spec.outputs) {
      unawaited(_send(f));
      final p = f.periodMs;
      if (p != null) _tx.add(Timer.periodic(Duration(milliseconds: p), (_) => _send(f)));
    }
  }

  void _stopTx() {
    for (final t in _tx) {
      t.cancel();
    }
    _tx.clear();
  }

  Future<void> _send(OutputFrame f) async {
    if (!isConnected || !_writing.add(f)) return;
    try {
      final bytes = FrameCodec.encode(f, lookup, _seq++);
      await transport.write(bleId, spec.transport.service, f.characteristic, bytes, withResponse: f.withResponse);
    } catch (_) {
      writeFailures++;
    } finally {
      _writing.remove(f);
    }
  }

  void _onFrame(InputFrame f, Uint8List bytes) {
    final v = FrameCodec.decode(f, bytes);
    if (v == null) return;
    _device.addAll(v);
    deviceDataAt = DateTime.now();
    _notify();
  }

  void _setStatus(LinkStatus s) {
    if (_status == s) return;
    _status = s;
    final id = deviceId;
    if (id != null) DeclarativeStatusHub.instance.publish(id, s);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(disconnect());
    super.dispose();
  }
}
