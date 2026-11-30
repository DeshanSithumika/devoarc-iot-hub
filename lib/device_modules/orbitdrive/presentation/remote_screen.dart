import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/lan_client.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/section_card.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';

/// Wi-Fi remote control: secure login (challenge-response, signed requests), then a control panel that works
/// without Bluetooth from anywhere on the same network.
class RemoteScreen extends ConsumerWidget {
  const RemoteScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lan = ref.watch(orbitLanProvider);
    return lan.loggedIn ? const _Panel() : const _Login();
  }
}

class _Login extends ConsumerStatefulWidget {
  const _Login();
  @override
  ConsumerState<_Login> createState() => _LoginState();
}

class _LoginState extends ConsumerState<_Login> {
  final _host = TextEditingController(), _pass = TextEditingController();
  bool _remember = true, _hide = true, _triedSaved = false;
  LanCredential? _saved;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final lan = ref.read(orbitLanProvider), wifi = ref.read(orbitDeviceWifiProvider);
    _saved = await lan.savedCredential();
    _host.text = wifi.ip ?? lan.host ?? _saved?.host ?? '';
    if (mounted) setState(() {});
    // one automatic attempt with the remembered key
    if (_saved != null && _host.text.isNotEmpty && !_triedSaved) {
      _triedSaved = true;
      await lan.login(_host.text, saved: _saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lan = ref.watch(orbitLanProvider), wifi = ref.watch(orbitDeviceWifiProvider);
    if (_host.text.isEmpty && wifi.ip != null) _host.text = wifi.ip!;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 8),
        const Center(child: OrbitBadge(size: 96)),
        const SizedBox(height: 12),
        Center(child: Text('Wi-Fi remote', style: Theme.of(context).textTheme.headlineMedium)),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Control your OrbitDrive from this phone over your home or office Wi-Fi.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.oc.text2),
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _host,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: 'Device address',
            hintText: 'e.g. 192.168.1.40',
            prefixIcon: const Icon(Icons.router_outlined),
            helperText: wifi.ip != null
                ? 'Found over Bluetooth: ${wifi.ip}'
                : 'Shown in Device > Wi-Fi, or on the OrbitDrive under Settings > Wi-Fi',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _pass,
          obscureText: _hide,
          onSubmitted: (_) => _login(),
          decoration: InputDecoration(
            labelText: 'Remote password',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _hide = !_hide),
            ),
            helperText: _saved != null ? 'Leave empty to use the remembered key' : null,
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _remember,
          onChanged: (v) => setState(() => _remember = v ?? true),
          title: const Text('Remember on this phone'),
          subtitle: const Text('Stores a derived key in the secure keystore, never the password', style: TextStyle(fontSize: 12)),
        ),
        if (lan.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: context.oc.err, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(lan.error!, style: TextStyle(color: context.oc.err)),
                ),
              ],
            ),
          ),
        FilledButton.icon(
          onPressed: lan.busy ? null : _login,
          icon: lan.busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.login),
          label: Text(lan.busy ? 'Checking…' : 'Log in'),
        ),
        const SizedBox(height: 24),
        const SectionCard(
          title: 'Before you start',
          icon: Icons.checklist,
          children: [
            Text(
              '1. Device tab > Wi-Fi: connect the OrbitDrive to your Wi-Fi and choose "Always on".\n'
              '2. Device tab > Remote control password: set a password.\n'
              '3. Your phone must be on the same Wi-Fi network.',
              style: TextStyle(height: 1.5),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _login() async {
    final h = _host.text.trim();
    if (h.isEmpty) {
      toast(context, 'Enter the device address');
      return;
    }
    FocusScope.of(context).unfocus();
    final lan = ref.read(orbitLanProvider);
    final ok = await lan.login(
      h,
      password: _pass.text.isEmpty ? null : _pass.text,
      saved: _pass.text.isEmpty ? _saved : null,
      remember: _remember,
    );
    if (ok) _pass.clear();
  }
}

class _Panel extends ConsumerStatefulWidget {
  const _Panel();
  @override
  ConsumerState<_Panel> createState() => _PanelState();
}

class _PanelState extends ConsumerState<_Panel> {
  double? _brightness;

  @override
  Widget build(BuildContext context) {
    final lan = ref.watch(orbitLanProvider);
    final st = (lan.status['status'] as Map?) ?? const {};
    final cfg = (lan.status['cfg'] as Map?) ?? const {};
    final dash = (lan.status['dash'] as Map?) ?? const {};
    final power = (st['power'] as Map?) ?? const {};
    final wifi = (st['wifi'] as Map?) ?? const {};
    final weather = dash['weather'] as Map?;
    final settings = DeviceSettings()..updateFromJson(cfg.cast<String, dynamic>());
    final pct = (power['pct'] as num?)?.toInt();
    final localTime = (dash['local_time'] as num?)?.toInt();
    String timeText = '--:--';
    if (localTime != null) {
      final t = DateTime.fromMillisecondsSinceEpoch(localTime * 1000, isUtc: true);
      timeText = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }
    return RefreshIndicator(
      onRefresh: lan.refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(colors: [context.oc.bg3, context.oc.bg2]),
              border: Border.all(color: context.oc.line, width: 0.6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(timeText, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, height: 1)),
                      const SizedBox(height: 4),
                      Text('Time from ${dash['time_src'] ?? '-'} · ${lan.host}', style: TextStyle(color: context.oc.text2, fontSize: 12)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          StatusPill('Logged in', context.oc.ok, icon: Icons.verified_user_outlined),
                          if (power['measured'] == true)
                            StatusPill(
                              '$pct%',
                              (pct ?? 100) < 20 ? context.oc.warn : context.oc.text2,
                              icon: batteryIcon(pct, charging: power['state'] == 'charging'),
                            ),
                          if (wifi['rssi'] != null)
                            StatusPill('${wifi['rssi']} dBm', context.oc.text2, icon: wifiIcon((wifi['rssi'] as num).toInt())),
                          if (dash['phone'] == true) StatusPill('Phone linked', context.oc.accent, icon: Icons.bluetooth_connected),
                        ],
                      ),
                    ],
                  ),
                ),
                if (weather != null)
                  Column(
                    children: [
                      Text('${(weather['temp'] as num).round()}°', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
                      Text('${weather['text']}', style: TextStyle(color: context.oc.text2, fontSize: 12)),
                      if (weather['max'] != null)
                        Text(
                          '${(weather['max'] as num).round()}° / ${(weather['min'] as num).round()}°',
                          style: TextStyle(color: context.oc.text2, fontSize: 12),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (lan.error != null)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Text(lan.error!, style: TextStyle(color: context.oc.warn)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                QuickAction(Icons.my_location, 'Find', () => lan.command('IDENTIFY')),
                QuickAction(Icons.chat_bubble_outline, 'Message', () async {
                  final t = await askMessage(context);
                  if (t != null) {
                    final ok = await lan.message(t);
                    if (context.mounted) toast(context, ok ? 'Message shown' : 'Not sent');
                  }
                }),
                QuickAction(Icons.sync, 'Sync', () => lan.command('SYNC_NOW')),
                QuickAction(Icons.notifications_off_outlined, 'Clear alerts', () => lan.command('CLEAR_NOTIFICATIONS')),
              ],
            ),
          ),
          SectionCard(
            title: 'Display',
            icon: Icons.brightness_6,
            children: [
              Text('Brightness ${(_brightness ?? settings.brightness.toDouble()).round()}%'),
              Slider(
                min: 5,
                max: 100,
                divisions: 19,
                value: (_brightness ?? settings.brightness.toDouble()).clamp(5, 100),
                onChanged: (v) => setState(() => _brightness = v),
                onChangeEnd: (v) async {
                  await lan.config({'brightness': v.round()});
                  setState(() => _brightness = null);
                },
              ),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Orbit')),
                  ButtonSegment(value: 1, label: Text('Midnight')),
                  ButtonSegment(value: 2, label: Text('Amber')),
                ],
                selected: {settings.theme},
                onSelectionChanged: (v) => lan.config({'theme': v.first}),
              ),
              const SizedBox(height: 10),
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
                    ChoiceChip(
                      label: Text(name),
                      selected: dash['screen'] == i,
                      onSelected: (_) => lan.command('SHOW_SCREEN', value: i),
                    ),
                ],
              ),
            ],
          ),
          SectionCard(
            title: 'Power',
            icon: Icons.eco_outlined,
            children: [
              SegmentedButton<PowerMode>(
                segments: [
                  for (final m in PowerMode.values)
                    ButtonSegment(
                      value: m,
                      label: Text(m.label, style: const TextStyle(fontSize: 12)),
                    ),
                ],
                selected: {settings.powerMode},
                onSelectionChanged: (v) => lan.config({
                  'power': {'mode': v.first.index},
                }),
              ),
              const SizedBox(height: 6),
              Text(settings.powerMode.help, style: TextStyle(color: context.oc.text2, fontSize: 12.5)),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('24-hour clock'),
                value: settings.clock24,
                onChanged: (v) => lan.config({'clock24': v}),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Speed in mph'),
                value: settings.mph,
                onChanged: (v) => lan.config({'unit': v ? 'mph' : 'kmh'}),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(onPressed: lan.logout, icon: const Icon(Icons.logout), label: const Text('Log out')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await lan.forgetCredential();
                      await lan.logout();
                      if (context.mounted) toast(context, 'Remembered key removed from this phone');
                    },
                    icon: const Icon(Icons.key_off_outlined),
                    label: const Text('Forget key'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Updated ${lan.lastUpdate == null ? '-' : '${DateTime.now().difference(lan.lastUpdate!).inSeconds}s ago'} · requests are signed and verified',
              style: TextStyle(color: context.oc.text2, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
