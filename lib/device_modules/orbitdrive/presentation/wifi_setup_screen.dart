import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';

/// Pair the OrbitDrive with a Wi-Fi network: the device scans, the user picks a network and types the password,
/// which goes to the device over the encrypted Bluetooth link only. Then pick how the device uses Wi-Fi.
class WifiSetupScreen extends ConsumerStatefulWidget {
  const WifiSetupScreen({super.key});
  @override
  ConsumerState<WifiSetupScreen> createState() => _WifiSetupScreenState();
}

class _WifiSetupScreenState extends ConsumerState<WifiSetupScreen> {
  WifiMode _mode = WifiMode.eco;
  bool _modeLoaded = false;
  String? _connectingTo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(orbitDeviceWifiProvider).scan());
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(orbitDeviceWifiProvider), l = ref.watch(orbitLinkProvider);
    if (!_modeLoaded && l.deviceConfig.isNotEmpty) {
      _modeLoaded = true;
      _mode = w.mode == WifiMode.off ? WifiMode.eco : w.mode;
    }
    final st = w.state;
    final done = _connectingTo != null && st == WifiLinkState.connected;
    final failed =
        _connectingTo != null && (st == WifiLinkState.wrongPassword || st == WifiLinkState.noNetwork || st == WifiLinkState.failed);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Device Wi-Fi'),
        actions: [IconButton(onPressed: w.scanning || !l.ready ? null : w.scan, icon: const Icon(Icons.refresh), tooltip: 'Scan again')],
      ),
      body: OrbitScope(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (!l.ready)
              Card(
                child: ListTile(
                  leading: Icon(Icons.bluetooth_disabled, color: context.oc.warn),
                  title: Text('Connect the OrbitDrive over Bluetooth first'),
                ),
              ),
            if (_connectingTo != null)
              Card(
                child: ListTile(
                  leading: done
                      ? Icon(Icons.check_circle, color: context.oc.ok)
                      : failed
                      ? Icon(Icons.error_outline, color: context.oc.err)
                      : const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
                  title: Text(
                    done
                        ? 'Connected to $_connectingTo'
                        : failed
                        ? st.label
                        : 'Connecting to $_connectingTo…',
                  ),
                  subtitle: Text(
                    done
                        ? 'Address ${w.ip ?? '-'}. ${_mode == WifiMode.eco ? 'In Eco mode the radio now turns off until the next sync.' : ''}'
                        : failed
                        ? (st == WifiLinkState.wrongPassword
                              ? 'Check the password and try again.'
                              : 'Move closer to the router, or check the network is 2.4 GHz.')
                        : 'This can take up to 20 seconds.',
                  ),
                ),
              ),
            const SectionLabel('How should OrbitDrive use Wi-Fi?'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<WifiMode>(
                segments: const [
                  ButtonSegment(value: WifiMode.off, label: Text('Off'), icon: Icon(Icons.wifi_off)),
                  ButtonSegment(value: WifiMode.eco, label: Text('Eco'), icon: Icon(Icons.eco_outlined)),
                  ButtonSegment(value: WifiMode.always, label: Text('Always'), icon: Icon(Icons.wifi)),
                ],
                selected: {_mode},
                onSelectionChanged: (v) async {
                  setState(() => _mode = v.first);
                  if (w.savedSsid.isNotEmpty && l.ready) {
                    final ok = await w.setMode(_mode);
                    if (context.mounted) toast(context, ok ? 'Wi-Fi mode: ${_mode.label}' : 'Not saved: not connected');
                  }
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(_mode.help, style: TextStyle(color: context.oc.text2, fontSize: 13)),
            ),
            const SectionLabel('Phone hotspot'),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.wifi_tethering, color: context.oc.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            w.hotspotSsid.isEmpty ? 'Use my phone\'s hotspot' : w.hotspotSsid,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (w.hotspotSsid.isNotEmpty)
                          Switch(value: w.hotspotEnabled, onChanged: l.ready ? (v) => w.enableHotspot(v) : null),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      w.onHotspot ? 'Connected through your hotspot now (${w.ip ?? ''}).' : 'When your phone\'s hotspot is on, the OrbitDrive connects to it first (for example in the car), and goes back to your normal Wi-Fi when it is off.',
                      style: TextStyle(color: w.onHotspot ? context.oc.ok : context.oc.text2, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: l.ready ? _setupHotspot : null,
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(w.hotspotSsid.isEmpty ? 'Set up hotspot' : 'Change'),
                        ),
                        if (w.hotspotSsid.isNotEmpty)
                          TextButton(
                            onPressed: l.ready
                                ? () async {
                                    final ok = await w.forgetHotspot();
                                    if (context.mounted) toast(context, ok ? 'Hotspot removed' : 'Not sent');
                                  }
                                : null,
                            child: const Text('Remove'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SectionLabel('Networks the OrbitDrive can see'),
            if (w.scanning) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: LinearProgressIndicator()),
            if (!w.scanning && w.networks.isEmpty)
              Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'No networks found yet. Tap refresh. Only 2.4 GHz networks are supported.',
                  style: TextStyle(color: context.oc.text2),
                ),
              ),
            for (final n in w.networks)
              Card(
                child: ListTile(
                  leading: Icon(
                    n.bars >= 4
                        ? Icons.wifi
                        : n.bars == 3
                        ? Icons.wifi_2_bar
                        : Icons.wifi_1_bar,
                    color: context.oc.accent,
                  ),
                  title: Text(n.ssid),
                  subtitle: Text('${n.rssi} dBm${n.ssid == w.savedSsid ? ' · saved' : ''}'),
                  trailing: n.locked ? const Icon(Icons.lock_outline, size: 18) : null,
                  onTap: l.ready ? () => _join(n) : null,
                ),
              ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.add),
                title: const Text('Hidden network…'),
                onTap: l.ready ? () => _join(null) : null,
              ),
            ),
            if (w.savedSsid.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: OutlinedButton.icon(
                  icon: Icon(Icons.delete_outline, color: context.oc.err),
                  label: Text('Forget "${w.savedSsid}" on the device'),
                  onPressed: l.ready
                      ? () async {
                          final ok = await w.forget();
                          if (context.mounted) toast(context, ok ? 'Wi-Fi forgotten on the device' : 'Not sent');
                          setState(() => _connectingTo = null);
                        }
                      : null,
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                'The password is sent to the OrbitDrive only over the encrypted Bluetooth link and is never shown again.',
                style: TextStyle(color: context.oc.text2, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Hotspot name/password: Android and iOS do not let apps read them, so the user types them (or picks the
  /// name from the device scan while the hotspot is on).
  Future<void> _setupHotspot() async {
    final w = ref.read(orbitDeviceWifiProvider);
    final ssidC = TextEditingController(text: w.hotspotSsid), passC = TextEditingController();
    var hide = true;
    final seen = w.networks.map((n) => n.ssid).toList();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Phone hotspot'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Find these in your phone\'s Settings > Hotspot & tethering (Android) or Settings > Personal Hotspot (iPhone).',
                  style: TextStyle(color: context.oc.text2, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ssidC,
                  decoration: const InputDecoration(labelText: 'Hotspot name'),
                  maxLength: Limits.ssid,
                ),
                if (seen.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in seen.take(6))
                        ActionChip(
                          label: Text(s, style: const TextStyle(fontSize: 12)),
                          onPressed: () => set(() => ssidC.text = s),
                        ),
                    ],
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: passC,
                  obscureText: hide,
                  maxLength: Limits.pass,
                  decoration: InputDecoration(
                    labelText: w.hotspotSsid.isEmpty ? 'Hotspot password' : 'Hotspot password (empty = keep)',
                    suffixIcon: IconButton(
                      icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => set(() => hide = !hide),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Set the hotspot to 2.4 GHz: Android "AP band: 2.4 GHz" or "Extend compatibility"; iPhone "Maximise Compatibility". The OrbitDrive cannot see 5 GHz hotspots.',
                  style: TextStyle(color: context.oc.warn, fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    final ssid = ssidC.text.trim();
    if (ssid.isEmpty) return;
    final ok = await w.setHotspot(ssid, passC.text);
    if (mounted) {
      toast(context, ok ? 'Hotspot saved. Turn your hotspot on and the OrbitDrive will join it.' : 'Not sent: device not connected');
    }
  }

  Future<void> _join(WifiNetwork? n) async {
    final ssidC = TextEditingController(text: n?.ssid ?? ''), passC = TextEditingController();
    var hide = true;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(n == null ? 'Hidden network' : n.ssid),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (n == null)
                TextField(
                  controller: ssidC,
                  decoration: const InputDecoration(labelText: 'Network name (SSID)'),
                  maxLength: Limits.ssid,
                ),
              if (n == null || n.locked)
                TextField(
                  controller: passC,
                  autofocus: n != null,
                  obscureText: hide,
                  maxLength: Limits.pass,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: IconButton(
                      icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => set(() => hide = !hide),
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Connect')),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    final ssid = ssidC.text.trim();
    if (ssid.isEmpty) return;
    final w = ref.read(orbitDeviceWifiProvider);
    final mode = _mode == WifiMode.off ? WifiMode.eco : _mode;
    setState(() {
      _connectingTo = ssid;
      _mode = mode;
    });
    final ok = await w.connect(ssid, passC.text, mode);
    if (!ok && mounted) {
      setState(() => _connectingTo = null);
      toast(context, 'Not sent: device not connected');
    }
  }
}
