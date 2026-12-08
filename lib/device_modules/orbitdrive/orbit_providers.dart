import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/device_link.dart';
import '../../core/storage/secure_store.dart';
import '../../features/devices/data/device_repository.dart';
import '../../features/devices/domain/registered_device.dart';
import '../../features/modules/data/module_repository.dart';
import '../../features/notifications/data/event_log.dart';
import 'data/ble_manager.dart';
import 'data/ble_transport.dart';
import 'data/command_gate.dart';
import 'data/device_discovery.dart';
import 'data/lan_client.dart';
import 'data/native_bridge.dart';
import 'services/device_wifi_service.dart';
import 'services/firmware_update_service.dart';
import 'services/gps_service.dart';
import 'services/media_service.dart';
import 'services/notification_service.dart';
import 'services/orbit_sync.dart';
import 'services/permission_manager.dart';
import 'services/time_service.dart';
import 'services/timer_service.dart';
import 'services/trip_service.dart';
import 'services/weather_service.dart';

const kOrbitModuleId = 'devoarc.orbitdrive';

/// Composition root of the OrbitDrive module (was AppServices in the stand-alone app): one instance of
/// every service. Lives as long as the app; [start]/[stop] follow module activation.
class OrbitServices with WidgetsBindingObserver {
  OrbitServices({
    required BleTransport transport,
    required SecureStore secureStore,
    required this.gate,
    required this.devices,
    required this.events,
  }) : link = BleManager(transport),
       discovery = DeviceDiscovery(transport),
       lan = LanClient(storage: secureStore, gate: gate) {
    deviceWifi = DeviceWifiService(link, gate: gate);
    trip = TripService(gps);
    firmware = FirmwareUpdateService(link);
    sync = OrbitSync(ble: link, gps: gps, weather: weather, media: media, notifications: notifications, time: time)
      ..wifi = deviceWifi
      ..trip = trip
      ..firmware = firmware
      ..gate = gate;
    link.addListener(_onLinkChanged);
  }

  final CommandGate gate;
  final DeviceRepository devices;
  final EventLog events;

  final BleManager link;
  final DeviceDiscovery discovery;
  final LanClient lan;
  final permissions = PermissionManager();
  final gps = GpsService();
  final weather = WeatherService();
  final media = MediaService();
  final notifications = NotificationService();
  final time = TimeService();
  final timer = TimerService();
  late final DeviceWifiService deviceWifi;
  late final TripService trip;
  late final FirmwareUpdateService firmware;
  late final OrbitSync sync;

  bool _started = false;
  bool get started => _started;

  /// Hub device record that the link currently targets (null while pairing a new device).
  RegisteredDevice? activeDevice;

  /// Set while the pairing flow drives the link, so connection events are not logged for an
  /// unregistered device.
  bool pairingInProgress = false;

  final _statusController = StreamController<LinkPhase>.broadcast();
  Stream<LinkPhase> get phaseStream => _statusController.stream;
  LinkPhase _lastPhase = LinkPhase.idle;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    await notifications.load();
    await gps.load();
    media.start();
    notifications.start();
    sync.start();
    await lan.loadHost();
    await trip.load();
    await permissions.refresh();
    if (permissions.location) await gps.start();
    await NativeBridge.requestListenerRebind();
    await connectRegistered();
  }

  /// Connects to the most recently used registered OrbitDrive (one link at a time, as before).
  Future<void> connectRegistered({String? excludeId}) async {
    final list = (await devices.forModule(kOrbitModuleId)).where((d) => d.id != excludeId).toList();
    if (list.isEmpty) return;
    list.sort((a, b) => (b.lastConnectedAt ?? b.createdAt).compareTo(a.lastConnectedAt ?? a.createdAt));
    if (permissions.bluetooth) await select(list.first);
  }

  /// Points the link at [d] (no-op when it already targets it).
  Future<void> select(RegisteredDevice d) async {
    activeDevice = d;
    if (link.deviceId == d.hardwareId && link.phase != LinkPhase.idle) return;
    link.connect(d.hardwareId, d.name);
  }

  Future<void> stop() async {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    sync.stop();
    await discovery.stop();
    await link.disconnect();
    await lan.logout();
    await gps.shutdown();
    await media.stop();
    await notifications.stop();
    timer.stop();
  }

  /// Device removed from the hub: drop the link and the module's state for it.
  Future<void> forgetDevice(RegisteredDevice d) async {
    if (link.deviceId == d.hardwareId) {
      await link.forget();
      await lan.forgetAll();
    }
    if (activeDevice?.id == d.id) activeDevice = null;
  }

  /// Logs connect/disconnect on real transitions and records firmware on each new connection.
  void _onLinkChanged() {
    final p = link.phase;
    if (p == _lastPhase) return;
    final was = _lastPhase;
    _lastPhase = p;
    _statusController.add(p);
    final d = activeDevice;
    if (d == null || pairingInProgress || link.deviceId != d.hardwareId) return;
    if (p == LinkPhase.ready) {
      unawaited(devices.recordConnection(d.id, firmwareVersion: link.fwInfo['fw'] as String?));
      unawaited(events.add(EventKind.deviceConnected, '${d.name} connected', deviceId: d.id));
    } else if (was == LinkPhase.ready) {
      unawaited(
        events.add(
          EventKind.deviceDisconnected,
          '${d.name} disconnected',
          body: p == LinkPhase.idle ? '' : 'Reconnecting automatically.',
          deviceId: d.id,
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(onResume());
  }

  Future<void> onResume() async {
    if (!_started) return;
    await permissions.refresh();
    await NativeBridge.requestListenerRebind();
    await notifications.resync();
    if (permissions.location) await gps.start();
    if (permissions.bluetooth && link.phase == LinkPhase.idle && link.deviceId == null) await connectRegistered();
  }
}

/// Overridable in tests.
final orbitBleTransportProvider = Provider<BleTransport>((ref) => UniversalBleTransport());

final orbitServicesProvider = Provider<OrbitServices>((ref) {
  final gate = CommandGate(() => ref.read(moduleEntryProvider(kOrbitModuleId))?.manifest.commands);
  return OrbitServices(
    transport: ref.read(orbitBleTransportProvider),
    secureStore: ref.read(secureStoreProvider),
    gate: gate,
    devices: ref.read(deviceRepositoryProvider),
    events: ref.read(eventLogProvider),
  );
});

// ChangeNotifier views of the services, for ConsumerWidgets.
final orbitLinkProvider = ChangeNotifierProvider<BleManager>((ref) => ref.watch(orbitServicesProvider).link);
final orbitDiscoveryProvider = ChangeNotifierProvider<DeviceDiscovery>((ref) => ref.watch(orbitServicesProvider).discovery);
final orbitPermissionsProvider = ChangeNotifierProvider<PermissionManager>((ref) => ref.watch(orbitServicesProvider).permissions);
final orbitGpsProvider = ChangeNotifierProvider<GpsService>((ref) => ref.watch(orbitServicesProvider).gps);
final orbitWeatherProvider = ChangeNotifierProvider<WeatherService>((ref) => ref.watch(orbitServicesProvider).weather);
final orbitMediaProvider = ChangeNotifierProvider<MediaService>((ref) => ref.watch(orbitServicesProvider).media);
final orbitNotificationsProvider = ChangeNotifierProvider<NotificationService>((ref) => ref.watch(orbitServicesProvider).notifications);
final orbitSyncProvider = ChangeNotifierProvider<OrbitSync>((ref) => ref.watch(orbitServicesProvider).sync);
final orbitDeviceWifiProvider = ChangeNotifierProvider<DeviceWifiService>((ref) => ref.watch(orbitServicesProvider).deviceWifi);
final orbitLanProvider = ChangeNotifierProvider<LanClient>((ref) => ref.watch(orbitServicesProvider).lan);
final orbitTripProvider = ChangeNotifierProvider<TripService>((ref) => ref.watch(orbitServicesProvider).trip);
final orbitFirmwareProvider = ChangeNotifierProvider<FirmwareUpdateService>((ref) => ref.watch(orbitServicesProvider).firmware);
final orbitTimerProvider = ChangeNotifierProvider<TimerService>((ref) => ref.watch(orbitServicesProvider).timer);

/// Hub status of the OrbitDrive link for [device] (offline when the link targets another device).
Stream<LinkStatus> orbitStatusStream(OrbitServices s, RegisteredDevice device) async* {
  LinkStatus current() => s.link.deviceId == device.hardwareId ? linkStatusFor(s.link.phase) : LinkStatus.disconnected;
  yield current();
  await for (final _ in s.phaseStream) {
    yield current();
  }
}
