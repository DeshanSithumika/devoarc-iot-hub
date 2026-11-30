import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ble_manager.dart';
import '../data/ble_protocol.dart';
import '../data/lan_client.dart';
import '../orbit_providers.dart';
import 'orbit_sync.dart';

/// Sends an action to the OrbitDrive over whichever link is up: Bluetooth first, Wi-Fi (LAN) otherwise.
/// A command is reported as sent only when a link exists and it passed manifest validation.
class DeviceControl {
  final BleManager ble;
  final OrbitSync sync;
  final LanClient lan;
  DeviceControl(this.ble, this.sync, this.lan);

  static DeviceControl of(WidgetRef ref, {bool listen = true}) => listen
      ? DeviceControl(ref.watch(orbitLinkProvider), ref.watch(orbitSyncProvider), ref.watch(orbitLanProvider))
      : DeviceControl(ref.read(orbitLinkProvider), ref.read(orbitSyncProvider), ref.read(orbitLanProvider));

  bool get available => ble.ready || lan.loggedIn;
  String get via => ble.ready ? 'Bluetooth' : (lan.loggedIn ? 'Wi-Fi' : 'not connected');

  /// Why the last command was refused, if it was rejected by validation.
  String? get lastRejection => sync.gate?.lastRejection;

  Future<bool> command(OrbitCommand c, {int? value}) async {
    if (ble.ready) return sync.command(c, value: value);
    if (lan.loggedIn) return lan.command(c.wire, value: value);
    return false;
  }

  Future<bool> message(String text) async {
    if (ble.ready) return sync.sendText(text);
    if (lan.loggedIn) return lan.message(text);
    return false;
  }
}
