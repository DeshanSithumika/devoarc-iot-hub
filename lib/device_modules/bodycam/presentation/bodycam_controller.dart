import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/device/device_link.dart';
import '../../../features/devices/data/device_repository.dart';
import '../../../features/notifications/data/event_log.dart';
import '../data/camera_api.dart';
import '../data/connection_store.dart';
import '../domain/camera_status.dart';
import '../domain/pairing_info.dart';

/// Camera link as the BodyCam firmware/API sees it.
enum BodyCamLink { notConfigured, connecting, connected, unreachable, unauthorized }

LinkStatus toLinkStatus(BodyCamLink l) => switch (l) {
  BodyCamLink.notConfigured => LinkStatus.notConfigured,
  BodyCamLink.connecting => LinkStatus.connecting,
  BodyCamLink.connected => LinkStatus.connected,
  BodyCamLink.unreachable => LinkStatus.disconnected,
  BodyCamLink.unauthorized => LinkStatus.unauthorized,
};

/// Last known link status per device, for Core device lists. Published by live controllers only,
/// so watching it never starts polling a camera.
class BodyCamStatusHub {
  BodyCamStatusHub._();
  static final instance = BodyCamStatusHub._();

  final Map<String, LinkStatus> _current = {};
  final _changes = StreamController<(String, LinkStatus)>.broadcast();

  void publish(String deviceId, LinkStatus s) {
    if (_current[deviceId] == s) return;
    _current[deviceId] = s;
    _changes.add((deviceId, s));
  }

  Stream<LinkStatus> watch(String deviceId) async* {
    yield _current[deviceId] ?? LinkStatus.disconnected;
    yield* _changes.stream.where((e) => e.$1 == deviceId).map((e) => e.$2);
  }
}

/// State of one registered camera: connection settings, API client and 2-second status polling.
/// Lives only while one of its screens is open (autoDispose provider).
class BodyCamController extends ChangeNotifier {
  BodyCamController({required this.deviceId, required DeviceRepository devices, required this.events})
    : _devices = devices,
      _store = BodyCamConnectionStore(devices);

  final String deviceId;
  final DeviceRepository _devices;
  final EventLog events;
  final BodyCamConnectionStore _store;

  DeviceConnection connection = const DeviceConnection(host: DeviceConnection.apHost, token: '');
  CameraApi? _api;
  CameraStatus? status;
  BodyCamLink link = BodyCamLink.notConfigured;
  String? lastError;
  bool busy = false;

  Timer? _poll;
  bool _timeSent = false;
  bool _disposed = false;
  bool _recordedThisSession = false;
  bool _wasConnected = false;

  CameraApi? get api => _api;
  LinkStatus get linkStatus => toLinkStatus(link);

  Future<void> init() async {
    final d = await _devices.get(deviceId);
    if (_disposed) return;
    connection = await _store.load(deviceId, apSsid: d?.hardwareId ?? '');
    if (_disposed) return;
    _rebuildApi();
    _startPolling();
  }

  void _notify() {
    if (_disposed) return;
    BodyCamStatusHub.instance.publish(deviceId, linkStatus);
    notifyListeners();
  }

  Future<void> updateConnection(DeviceConnection c) async {
    await _store.save(deviceId, c);
    connection = c;
    _timeSent = false;
    _rebuildApi();
    await refresh();
  }

  /// Re-pairing from a QR sticker for this same camera: save credentials, join its Wi-Fi.
  /// Returns false if the phone did not join automatically (user joins manually).
  Future<bool> pair(PairingInfo info) async {
    final joined = await NetworkBinder.joinWifi(info.ssid, info.password);
    await updateConnection(
      DeviceConnection(host: DeviceConnection.apHost, token: info.token, apSsid: info.ssid, apPassword: info.password),
    );
    return joined;
  }

  /// After Bluetooth setup: the camera is on the phone's hotspot / a router at [ip].
  Future<void> useSharedNetwork(String ip) =>
      updateConnection(connection.copyWith(host: ip.isEmpty ? DeviceConnection.mdnsHost : ip, staIp: ip));

  /// Back to the camera's own Wi-Fi.
  Future<void> useCameraWifi({bool join = true}) async {
    if (join && connection.apSsid.isNotEmpty) {
      await NetworkBinder.joinWifi(connection.apSsid, connection.apPassword);
    }
    await updateConnection(connection.copyWith(host: DeviceConnection.apHost));
  }

  PairingInfo? get pairingInfo => connection.apSsid.isEmpty || connection.token.isEmpty
      ? null
      : PairingInfo(
          id: connection.apSsid.split('-').last,
          ssid: connection.apSsid,
          password: connection.apPassword,
          token: connection.token,
        );

  void _rebuildApi() {
    _api?.close();
    _api = connection.token.isEmpty ? null : CameraApi(host: connection.host, token: connection.token);
    link = _api == null ? BodyCamLink.notConfigured : BodyCamLink.connecting;
    status = null;
    _notify();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => refresh());
    unawaited(refresh());
  }

  bool _probing = false;

  Future<void> refresh() async {
    final api = _api;
    if (api == null || _disposed) return;
    try {
      if (link != BodyCamLink.connected) await NetworkBinder.routeFor(connection.host);
      final s = await api.status();
      if (_disposed) return;
      status = s;
      link = BodyCamLink.connected;
      lastError = null;
      _learnNetwork(s);
      _onConnected(s);
      if (!_timeSent) {
        _timeSent = true;
        unawaited(api.syncTime().catchError((Object _) => _timeSent = false));
      }
    } on CameraApiException catch (e) {
      link = e.statusCode == 401 ? BodyCamLink.unauthorized : BodyCamLink.unreachable;
      lastError = e.message;
      _onLost();
    } catch (_) {
      link = BodyCamLink.unreachable;
      status = null;
      _timeSent = false;
      _onLost();
      unawaited(_probeOtherAddresses());
    }
    _notify();
  }

  void _onConnected(CameraStatus s) {
    if (!_recordedThisSession) {
      _recordedThisSession = true;
      unawaited(_devices.recordConnection(deviceId, firmwareVersion: s.version.isEmpty ? null : s.version).catchError((Object _) {}));
    }
    if (!_wasConnected) {
      _wasConnected = true;
      unawaited(_eventFor(EventKind.deviceConnected, 'connected'));
    }
  }

  void _onLost() {
    if (_wasConnected) {
      _wasConnected = false;
      unawaited(_eventFor(EventKind.deviceDisconnected, 'disconnected'));
    }
  }

  Future<void> _eventFor(EventKind kind, String verb) async {
    try {
      final name = (await _devices.get(deviceId))?.name ?? 'BodyCam';
      await events.add(kind, '$name $verb', deviceId: deviceId);
    } catch (_) {}
  }

  /// Remember the camera's address on the shared network (hotspot / router).
  void _learnNetwork(CameraStatus s) {
    final ip = s.network.staConnected ? s.network.staIp : '';
    if (ip.isNotEmpty && ip != connection.staIp) {
      connection = connection.copyWith(staIp: ip);
      unawaited(_store.save(deviceId, connection));
    }
  }

  /// The current address stopped answering (hotspot switched on/off, DHCP changed, phone
  /// moved between networks): try the other known addresses and switch to one that answers.
  Future<void> _probeOtherAddresses() async {
    if (_probing || connection.token.isEmpty || _disposed) return;
    _probing = true;
    try {
      for (final host in connection.candidates.skip(1)) {
        if (_disposed) return;
        await NetworkBinder.routeFor(host);
        final probe = CameraApi(host: host, token: connection.token);
        final ok = await probe.ping();
        probe.close();
        if (ok && !_disposed) {
          connection = connection.copyWith(host: host);
          await _store.save(deviceId, connection);
          _rebuildApi();
          await refresh();
          return;
        }
      }
      if (!_disposed) await NetworkBinder.routeFor(connection.host);
    } finally {
      _probing = false;
    }
  }

  /// Start/stop recording. Success is only shown once the camera's status confirms it.
  Future<void> toggleRecording() async {
    final api = _api;
    if (api == null || busy || link != BodyCamLink.connected) return;
    busy = true;
    _notify();
    try {
      if (status?.recording == true) {
        await api.stopRecording();
      } else {
        await api.startRecording();
      }
      lastError = null;
    } catch (e) {
      lastError = e.toString();
    } finally {
      busy = false;
      await refresh();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _api?.close();
    // No screen is showing this camera any more: drop the process-wide binding to the camera AP
    // so other modules and cloud calls get normal (internet) routing again.
    unawaited(NetworkBinder.release());
    BodyCamStatusHub.instance.publish(deviceId, LinkStatus.disconnected);
    super.dispose();
  }
}

/// One controller per registered camera; polling runs only while its screens watch it.
final bodyCamControllerProvider = ChangeNotifierProvider.autoDispose.family<BodyCamController, String>((ref, deviceId) {
  final c = BodyCamController(deviceId: deviceId, devices: ref.watch(deviceRepositoryProvider), events: ref.watch(eventLogProvider));
  unawaited(c.init());
  return c;
});
