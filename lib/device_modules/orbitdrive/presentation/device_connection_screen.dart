import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/device_control.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/section_card.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/diagnostics_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/firmware_update_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/device_wifi_service.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/remote_access_setup_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/wifi_setup_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/orbit_device_home.dart';

/// SCREEN - device: Bluetooth link, the device's own Wi-Fi, remote access, display controls, diagnostics.
class DeviceConnectionScreen extends ConsumerWidget {
  const DeviceConnectionScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(orbitLinkProvider), wifi = ref.watch(orbitDeviceWifiProvider);
    final ctl = DeviceControl.of(ref);
    final (label, color) = switch (l.phase) {
      LinkPhase.ready => ('Connected', context.oc.ok),
      LinkPhase.pairing => ('Pairing: enter the code shown on OrbitDrive', context.oc.warn),
      LinkPhase.connecting => ('Connecting…', context.oc.warn),
      LinkPhase.reconnecting => ('Reconnecting…', context.oc.warn),
      LinkPhase.failed => ('Connection failed', context.oc.err),
      LinkPhase.idle => ('Not connected', context.oc.text2),
    };
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const SectionLabel('Bluetooth'),
        SectionCard(
          title: l.deviceName ?? 'No device',
          icon: Icons.bluetooth,
          trailing: () {
            final (pl, pc, pp) = orbitLinkLabel(context, l.phase);
            return StatusPill(pl, pc, pulse: pp);
          }(),
          children: [
            KeyValue('Status', label, color: color),
            KeyValue('Firmware', '${l.fwInfo['fw'] ?? '-'} (${l.fwInfo['board'] ?? '-'})'),
            KeyValue('Signal', l.rssi == null ? '-' : '${SignalBars.quality(l.rssi)} · ${l.rssi} dBm'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (l.deviceId != null && l.phase == LinkPhase.idle)
                  FilledButton(onPressed: () => l.connect(l.deviceId!, l.deviceName ?? 'OrbitDrive'), child: const Text('Connect')),
                if (l.phase != LinkPhase.idle) OutlinedButton(onPressed: l.disconnect, child: const Text('Disconnect')),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'To forget this OrbitDrive, remove it from My Devices in the hub, then remove it in the phone\'s Bluetooth settings '
              'and use "Forget phone" on the device.',
              style: TextStyle(color: context.oc.text2, fontSize: 12),
            ),
          ],
        ),
        const SectionLabel('Wi-Fi'),
        SectionCard(
          title: wifi.onHotspot
              ? 'Phone hotspot: ${wifi.hotspotSsid}'
              : (wifi.savedSsid.isNotEmpty
                    ? wifi.savedSsid
                    : (wifi.hotspotSsid.isNotEmpty ? 'Hotspot: ${wifi.hotspotSsid}' : 'Device Wi-Fi not set up')),
          icon: Icons.wifi,
          trailing: l.ready ? StatusPill(wifi.mode == WifiMode.off ? 'Off' : wifi.state.label, _wifiColor(context, wifi)) : null,
          children: [
            Text(
              'With Wi-Fi the OrbitDrive gets time and weather by itself when your phone is away, and you can control it from this app on the same network.',
              style: TextStyle(color: context.oc.text2, fontSize: 13),
            ),
            const SizedBox(height: 8),
            if (wifi.ip != null) KeyValue('Address', '${wifi.ip}${wifi.hostName != null ? '  (${wifi.hostName}.local)' : ''}'),
            if (wifi.rssi != null) KeyValue('Signal', '${wifi.rssi} dBm'),
            KeyValue('Mode', wifi.mode.label),
            if (wifi.hotspotSsid.isNotEmpty)
              KeyValue('Phone hotspot', wifi.hotspotEnabled ? '${wifi.hotspotSsid} (preferred)' : '${wifi.hotspotSsid} (off)'),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: l.ready ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WifiSetupScreen())) : null,
              icon: const Icon(Icons.settings_ethernet),
              label: Text(wifi.savedSsid.isEmpty && wifi.hotspotSsid.isEmpty ? 'Set up Wi-Fi' : 'Wi-Fi settings'),
            ),
            if (!l.ready)
              Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Connect over Bluetooth to change Wi-Fi settings.', style: TextStyle(color: context.oc.text2, fontSize: 12)),
              ),
          ],
        ),
        SectionCard(
          title: 'Remote control password',
          icon: Icons.lock_outline,
          trailing: l.ready ? StatusPill(wifi.remoteEnabled ? 'On' : 'Off', wifi.remoteEnabled ? context.oc.ok : context.oc.text2) : null,
          children: [
            Text(
              'Lets this app control the OrbitDrive over Wi-Fi after logging in. The password never leaves your phone; only a derived key is sent to the device over encrypted Bluetooth.',
              style: TextStyle(color: context.oc.text2, fontSize: 13),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: l.ready ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RemoteAccessSetupScreen())) : null,
              icon: const Icon(Icons.key),
              label: Text(wifi.remoteEnabled ? 'Change or turn off' : 'Set password'),
            ),
          ],
        ),
        const SectionLabel('Display'),
        SectionCard(
          title: 'Control the display',
          icon: Icons.touch_app_outlined,
          children: [
            if (!ctl.available)
              Text('Connect over Bluetooth or log in over Wi-Fi to use these.', style: TextStyle(color: context.oc.text2)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, name) in const [
                  (0, 'Home'),
                  (1, 'Speed'),
                  (6, 'Trip'),
                  (2, 'Media'),
                  (3, 'Weather'),
                  (4, 'Alerts'),
                  (5, 'Settings'),
                ])
                  ActionChip(
                    label: Text(name),
                    onPressed: ctl.available ? () => ctl.command(OrbitCommand.showScreen, value: i) : null,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.notifications_off_outlined),
                  label: const Text('Clear alerts'),
                  onPressed: ctl.available ? () => ctl.command(OrbitCommand.clearNotifications) : null,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.my_location),
                  label: const Text('Find'),
                  onPressed: ctl.available ? () => ctl.command(OrbitCommand.identify) : null,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.bedtime_outlined),
                  label: const Text('Standby now'),
                  onPressed: ctl.available
                      ? () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Put OrbitDrive in standby?'),
                              content: const Text('It turns off and disconnects. Touch the head to wake it.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Standby')),
                              ],
                            ),
                          );
                          if (ok == true) await ctl.command(OrbitCommand.standby);
                        }
                      : null,
                ),
              ],
            ),
          ],
        ),
        const SectionLabel('Help'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.system_update),
            title: const Text('Firmware update'),
            subtitle: Text('Installed: ${l.fwInfo['fw'] ?? '-'} · update over Wi-Fi'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Firmware update')),
                  body: const OrbitScope(child: FirmwareUpdateScreen()),
                ),
              ),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.monitor_heart_outlined),
            title: const Text('Diagnostics'),
            subtitle: const Text('Signal, memory, battery, data counters, log'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Diagnostics')),
                  body: const OrbitScope(child: DiagnosticsScreen()),
                ),
              ),
            ),
          ),
        ),
        const SectionCard(
          title: 'Pairing help',
          icon: Icons.help_outline,
          children: [
            Text(
              'The link is encrypted. The first connection asks for a 6-digit code that the OrbitDrive shows on its screen. '
              'If pairing fails: remove the device from My Devices and in the phone\'s Bluetooth settings, choose "Forget phone" in the OrbitDrive settings, then connect again.',
            ),
          ],
        ),
      ],
    );
  }

  Color _wifiColor(BuildContext context, DeviceWifiService w) => switch (w.state) {
    WifiLinkState.connected => context.oc.ok,
    WifiLinkState.wrongPassword || WifiLinkState.noNetwork || WifiLinkState.failed => context.oc.err,
    WifiLinkState.connecting => context.oc.warn,
    _ => context.oc.text2,
  };
}
