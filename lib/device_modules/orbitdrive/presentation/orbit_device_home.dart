import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../features/devices/domain/registered_device.dart';
import '../data/ble_manager.dart';
import '../orbit_providers.dart';
import 'widgets/orbit_palette.dart';
import 'widgets/ui_kit.dart';
import 'dashboard_screen.dart';
import 'device_connection_screen.dart';
import 'remote_screen.dart';
import 'settings_screen.dart';

/// The stand-alone app's home (Dashboard, Device, Wi-Fi remote, Settings) for one registered OrbitDrive.
/// Pushed on top of the hub shell, so it uses its own inner navigation bar.
class OrbitDeviceHome extends ConsumerStatefulWidget {
  const OrbitDeviceHome({super.key, required this.device});
  final RegisteredDevice device;

  @override
  ConsumerState<OrbitDeviceHome> createState() => _OrbitDeviceHomeState();
}

class _OrbitDeviceHomeState extends ConsumerState<OrbitDeviceHome> {
  int _i = 0;
  static const _pages = [DashboardScreen(), DeviceConnectionScreen(), RemoteScreen(), SettingsScreen()];

  @override
  void initState() {
    super.initState();
    final s = ref.read(orbitServicesProvider);
    unawaited(() async {
      await s.start();
      if (s.permissions.bluetooth) await s.select(widget.device);
    }());
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(orbitLinkProvider);
    final (label, color, pulse) = orbitLinkLabel(context, l.phase);
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        titleSpacing: 0,
        title: Row(
          children: [
            const OrbitBadge(size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.device.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                  Text('OrbitDrive', style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 0.4)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: StatusPill(label, color, pulse: pulse),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: OrbitScope(
          child: IndexedStack(index: _i, children: _pages),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (i) {
          if (i != _i) HapticFeedback.selectionClick();
          setState(() => _i = i);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.speed_outlined), selectedIcon: Icon(Icons.speed), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.trip_origin_outlined), selectedIcon: Icon(Icons.trip_origin), label: 'Device'),
          NavigationDestination(icon: Icon(Icons.wifi_tethering_outlined), selectedIcon: Icon(Icons.wifi_tethering), label: 'Remote'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Settings'),
        ],
      ),
    );
  }
}

/// Short header label, colour and whether it is a transitional (pulsing) state.
(String, Color, bool) orbitLinkLabel(BuildContext context, LinkPhase p) => switch (p) {
  LinkPhase.ready => ('Connected', context.oc.ok, false),
  LinkPhase.pairing => ('Pairing', context.oc.warn, true),
  LinkPhase.connecting => ('Connecting', context.oc.warn, true),
  LinkPhase.reconnecting => ('Reconnecting', context.oc.warn, true),
  LinkPhase.failed => ('Failed', context.oc.err, false),
  LinkPhase.idle => ('Offline', context.oc.text2, false),
};
