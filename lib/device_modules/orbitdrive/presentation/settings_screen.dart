import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/native_bridge.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/section_card.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';

/// SCREEN 4 - device customisation (written to the device CONFIG characteristic) + notification privacy controls.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final DeviceSettings _s = DeviceSettings();
  bool _loaded = false;
  List<Map<String, String>> _apps = [];

  void _sync(BleManager l) {
    if (!_loaded && l.deviceConfig.isNotEmpty) {
      _s.updateFromJson(l.deviceConfig);
      _loaded = true;
    }
  }

  Future<void> _write(BleManager l) async {
    final ok = await l.writeConfig(_s.toCfg());
    if (mounted && !ok) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Not saved: device not connected')));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(orbitLinkProvider), n = ref.watch(orbitNotificationsProvider), perm = ref.watch(orbitPermissionsProvider);
    _sync(l);
    final enabled = l.ready;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const SectionLabel('OrbitDrive'),
        SectionCard(
          title: 'Display',
          icon: Icons.brightness_6,
          children: [
            if (!enabled) Text('Connect the OrbitDrive to change its settings.', style: TextStyle(color: context.oc.warn)),
            Text('Brightness ${_s.brightness}%'),
            Slider(
              min: 5,
              max: 100,
              divisions: 19,
              value: _s.brightness.toDouble(),
              onChanged: enabled ? (v) => setState(() => _s.brightness = v.round()) : null,
              onChangeEnd: enabled ? (_) => _write(l) : null,
            ),
            DropdownButtonFormField<int>(
              initialValue: _s.theme,
              decoration: const InputDecoration(labelText: 'Theme'),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Orbit')),
                DropdownMenuItem(value: 1, child: Text('Midnight')),
                DropdownMenuItem(value: 2, child: Text('Amber')),
              ],
              onChanged: enabled
                  ? (v) {
                      _s.theme = v ?? 0;
                      _write(l);
                    }
                  : null,
            ),
            const SizedBox(height: 12),
            const Text('Clock face'),
            const SizedBox(height: 6),
            SegmentedButton<int>(
              segments: [
                const ButtonSegment(value: 0, label: Text('Digital'), icon: Icon(Icons.looks_one_outlined)),
                const ButtonSegment(value: 1, label: Text('Analog'), icon: Icon(Icons.schedule)),
                ButtonSegment(value: 2, label: const Text('Eyes'), icon: const Icon(Icons.visibility_outlined), enabled: _s.displayExtras),
              ],
              selected: {_s.face},
              onSelectionChanged: enabled
                  ? (v) {
                      _s.face = v.first;
                      _write(l);
                    }
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Speed in mph'),
              value: _s.mph,
              onChanged: enabled
                  ? (v) {
                      _s.mph = v;
                      _write(l);
                    }
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('24-hour clock'),
              value: _s.clock24,
              onChanged: enabled
                  ? (v) {
                      _s.clock24 = v;
                      _write(l);
                    }
                  : null,
            ),
            DropdownButtonFormField<int>(
              initialValue: const [0, 30, 60, 120, 300].contains(_s.timeoutS) ? _s.timeoutS : 60,
              decoration: const InputDecoration(labelText: 'Display sleep on battery'),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Never')),
                DropdownMenuItem(value: 30, child: Text('30 s')),
                DropdownMenuItem(value: 60, child: Text('1 min')),
                DropdownMenuItem(value: 120, child: Text('2 min')),
                DropdownMenuItem(value: 300, child: Text('5 min')),
              ],
              onChanged: enabled
                  ? (v) {
                      _s.timeoutS = v ?? 60;
                      _write(l);
                    }
                  : null,
            ),
          ],
        ),
        SectionCard(
          title: 'Pop-ups & scrolling text',
          icon: Icons.notifications_active_outlined,
          children: [
            if (enabled && !_s.displayExtras)
              Text('Update the OrbitDrive firmware to use the eyes face, pop-ups and scrolling text.', style: TextStyle(color: context.oc.warn)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notification pop-up'),
              subtitle: const Text('Shows the app and message on the display when a notification arrives. Message text only appears if notification text is allowed below.'),
              value: _s.notifPopup,
              onChanged: enabled && _s.displayExtras
                  ? (v) {
                      _s.notifPopup = v;
                      _write(l);
                    }
                  : null,
            ),
            if (_s.notifPopup) ...[
              Text('Show for ${_s.popupS} s'),
              Slider(
                min: 3,
                max: 30,
                divisions: 27,
                value: _s.popupS.clamp(3, 30).toDouble(),
                label: '${_s.popupS} s',
                onChanged: enabled && _s.displayExtras ? (v) => setState(() => _s.popupS = v.round()) : null,
                onChangeEnd: enabled && _s.displayExtras ? (_) => _write(l) : null,
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Incoming call pop-up'),
              subtitle: const Text('Caller name with a ringing ring until the call ends. Off: the display switches to the notifications page instead.'),
              value: _s.callPopup,
              onChanged: enabled && _s.displayExtras
                  ? (v) {
                      _s.callPopup = v;
                      _write(l);
                    }
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Scroll long text'),
              subtitle: const Text('Long song titles, app names, callers and messages slide across the display instead of being cut off with "...".'),
              value: _s.scroll,
              onChanged: enabled && _s.displayExtras
                  ? (v) {
                      _s.scroll = v;
                      _write(l);
                    }
                  : null,
            ),
            Text('Tap the display to hide a pop-up. Max saver mode keeps text and eyes still to save battery.', style: TextStyle(color: context.oc.text2, fontSize: 12)),
          ],
        ),
        SectionCard(
          title: 'Speed alert',
          icon: Icons.warning_amber_outlined,
          children: [
            Text(_s.alertKmh == 0 ? 'Off' : 'Alert above ${_s.alertKmh} km/h', style: const TextStyle(fontWeight: FontWeight.w600)),
            Slider(
              min: 0,
              max: 140,
              divisions: 28,
              value: _s.alertKmh.clamp(0, 140).toDouble(),
              label: _s.alertKmh == 0 ? 'Off' : '${_s.alertKmh}',
              onChanged: enabled ? (v) => setState(() => _s.alertKmh = v.round()) : null,
              onChangeEnd: enabled ? (_) => _write(l) : null,
            ),
            Text(
              'The OrbitDrive ring turns red and the phone vibrates once when phone GPS speed goes over this. A reminder only: always follow the posted limit.',
              style: TextStyle(color: context.oc.text2, fontSize: 12),
            ),
          ],
        ),
        SectionCard(
          title: 'Night mode',
          icon: Icons.nights_stay_outlined,
          trailing: Switch(
            value: _s.nightOn,
            onChanged: enabled
                ? (v) {
                    setState(() => _s.nightOn = v);
                    _write(l);
                  }
                : null,
          ),
          children: [
            Text(
              'Caps the brightness at night so the display does not dazzle you, and saves battery.',
              style: TextStyle(color: context.oc.text2, fontSize: 12.5),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _timeButton(context, 'From', _s.nightFrom, enabled && _s.nightOn, (m) {
                    _s.nightFrom = m;
                    _write(l);
                  }),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _timeButton(context, 'To', _s.nightTo, enabled && _s.nightOn, (m) {
                    _s.nightTo = m;
                    _write(l);
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Night brightness ${_s.nightBright}%'),
            Slider(
              min: 5,
              max: 60,
              divisions: 11,
              value: _s.nightBright.clamp(5, 60).toDouble(),
              onChanged: enabled && _s.nightOn ? (v) => setState(() => _s.nightBright = v.round()) : null,
              onChangeEnd: enabled && _s.nightOn ? (_) => _write(l) : null,
            ),
          ],
        ),
        SectionCard(
          title: 'Power saving',
          icon: Icons.eco_outlined,
          children: [
            if (!enabled) Text('Connect the OrbitDrive to change its settings.', style: TextStyle(color: context.oc.warn)),
            SegmentedButton<PowerMode>(
              segments: [
                for (final m in PowerMode.values)
                  ButtonSegment(
                    value: m,
                    label: Text(m.label, style: const TextStyle(fontSize: 12)),
                  ),
              ],
              selected: {_s.powerMode},
              onSelectionChanged: enabled
                  ? (v) {
                      _s.powerMode = v.first;
                      _write(l);
                    }
                  : null,
            ),
            const SizedBox(height: 6),
            Text(_s.powerMode.help, style: TextStyle(color: context.oc.text2, fontSize: 12.5)),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: const [0, 5, 10, 30, 60].contains(_s.standbyMin) ? _s.standbyMin : 10,
              decoration: const InputDecoration(labelText: 'Deep standby when idle on battery'),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Never')),
                DropdownMenuItem(value: 5, child: Text('After 5 min')),
                DropdownMenuItem(value: 10, child: Text('After 10 min')),
                DropdownMenuItem(value: 30, child: Text('After 30 min')),
                DropdownMenuItem(value: 60, child: Text('After 1 hour')),
              ],
              onChanged: enabled
                  ? (v) {
                      _s.standbyMin = v ?? 10;
                      _write(l);
                    }
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              'Standby turns the OrbitDrive off after the display has been asleep this long with no phone connected. Touch the head to wake it; the clock keeps running. '
              'On USB power it never dims, sleeps or goes into standby.',
              style: TextStyle(color: context.oc.text2, fontSize: 12),
            ),
          ],
        ),
        const SectionLabel('Phone'),
        SectionCard(
          title: 'Notification forwarding',
          icon: Icons.privacy_tip_outlined,
          children: [
            if (!NativeBridge.supported)
              const Text('Not available on iOS (Apple does not allow it).')
            else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Forward notification alerts'),
                subtitle: const Text('App name, category and count only'),
                value: n.enabled,
                onChanged: (v) async {
                  final pm = ref.read(orbitServicesProvider).permissions;
                  await n.update(enabled: v);
                  if (v && !perm.notificationAccess) await pm.openNotificationAccess();
                },
              ),
              if (n.enabled)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    perm.notificationsReady ? Icons.check_circle : Icons.error_outline,
                    color: perm.notificationsReady ? context.oc.ok : context.oc.warn,
                  ),
                  title: Text(
                    !perm.notificationAccess
                        ? 'Notification access not allowed'
                        : perm.listenerConnected
                        ? 'Notification access allowed'
                        : 'Access allowed, listener not running',
                  ),
                  subtitle: perm.notificationsReady
                      ? null
                      : const Text(
                          'Turn on DevoArc IoT Hub in the list. If it is greyed out: App info > ⋮ > Allow restricted settings.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                  trailing: perm.notificationsReady
                      ? null
                      : TextButton(onPressed: perm.openNotificationAccess, child: const Text('Open settings')),
                ),
              if (n.enabled)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.send),
                    label: const Text('Send test alert to OrbitDrive'),
                    onPressed: enabled
                        ? () async {
                            final ok = await ref.read(orbitSyncProvider).sendTestAlert();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok ? 'Test alert sent. It should appear on the OrbitDrive.' : 'Not sent: device not connected',
                                  ),
                                ),
                              );
                            }
                          }
                        : null,
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show message preview'),
                subtitle: const Text(
                  'First 80 characters. Never codes, passwords or private notifications. Also must be enabled on the device.',
                ),
                value: n.preview,
                onChanged: n.enabled
                    ? (v) async {
                        await n.update(preview: v);
                        _s.preview = v;
                        if (enabled) await _write(l);
                      }
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Only selected apps'),
                value: n.allowListMode,
                onChanged: n.enabled ? (v) => n.update(allowListMode: v) : null,
              ),
              if (n.allowListMode) ...[
                TextButton.icon(
                  onPressed: () async {
                    final a = await NativeBridge.seenApps();
                    setState(() => _apps = a);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Show apps that sent notifications'),
                ),
                for (final a in _apps)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(a['label']!),
                    subtitle: Text(a['package']!, style: const TextStyle(fontSize: 11)),
                    value: n.allowed.contains(a['package']),
                    onChanged: (v) => n.update(
                      allowed: {...n.allowed}
                        ..removeWhere((p) => p == a['package'])
                        ..addAll(v == true ? [a['package']!] : []),
                    ),
                  ),
              ],
              Text(
                'Nothing is stored. Notification data is cleared on the device when the phone disconnects.',
                style: TextStyle(color: context.oc.text2, fontSize: 12),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _timeButton(BuildContext context, String label, int minutes, bool on, void Function(int) set) {
    final t = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    return OutlinedButton(
      onPressed: on
          ? () async {
              final r = await showTimePicker(context: context, initialTime: t);
              if (r != null) setState(() => set(r.hour * 60 + r.minute));
            }
          : null,
      child: Text('$label  ${t.format(context)}'),
    );
  }
}
