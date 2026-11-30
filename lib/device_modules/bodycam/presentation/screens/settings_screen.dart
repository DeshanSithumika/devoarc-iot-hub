import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';

import '../../domain/camera_status.dart';
import '../../domain/pairing_info.dart';
import '../bodycam_controller.dart';
import 'hotspot_setup_screen.dart';
import 'qr_scan_screen.dart';
import 'share_qr_screen.dart';

class BodyCamSettingsScreen extends ConsumerStatefulWidget {
  const BodyCamSettingsScreen({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<BodyCamSettingsScreen> createState() => _BodyCamSettingsScreenState();
}

class _BodyCamSettingsScreenState extends ConsumerState<BodyCamSettingsScreen> {
  final _host = TextEditingController();
  final _token = TextEditingController();
  CameraSettings? _cam;
  String? _camError;
  bool _saving = false;
  bool _filled = false;

  BodyCamController get _d => ref.read(bodyCamControllerProvider(widget.deviceId));

  void _fill(BodyCamController d) {
    _host.text = d.connection.host;
    _token.text = d.connection.token;
  }

  Future<void> _loadCam() async {
    final api = _d.api;
    if (api == null) return;
    try {
      final s = await api.settings();
      if (mounted) setState(() => _cam = s);
    } catch (e) {
      if (mounted) setState(() => _camError = e.toString());
    }
  }

  Future<void> _saveConnection() async {
    await _d.updateConnection(_d.connection.copyWith(host: _host.text.trim(), token: _token.text.trim()));
    if (!mounted) return;
    setState(() => _camError = null);
    await _loadCam();
  }

  /// Re-pair this camera from its QR sticker (e.g. after a firmware re-provisioning).
  Future<void> _rescan() async {
    final messenger = ScaffoldMessenger.of(context);
    final info = await Navigator.push<PairingInfo>(context, MaterialPageRoute(builder: (_) => const BodyCamQrScanScreen()));
    if (info == null || !mounted) return;
    final d = _d;
    if (d.connection.apSsid.isNotEmpty && info.ssid != d.connection.apSsid) {
      messenger.showSnackBar(
        const SnackBar(content: Text('This QR code belongs to a different camera. Add it as a new device from My Devices.')),
      );
      return;
    }
    final joined = await d.pair(info);
    if (!mounted) return;
    _fill(d);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          joined
              ? 'Pairing updated for BodyCam ${info.id}'
              : 'Saved. Now join Wi-Fi "${info.ssid}" in your phone settings (password on the sticker).',
        ),
        duration: const Duration(seconds: 6),
      ),
    );
    await _loadCam();
  }

  Future<void> _saveCam() async {
    final api = _d.api;
    final messenger = ScaffoldMessenger.of(context);
    if (api == null || _cam == null) return;
    setState(() => _saving = true);
    try {
      final s = await api.updateSettings(_cam!);
      if (mounted) setState(() => _cam = s);
      messenger.showSnackBar(const SnackBar(content: Text('Camera settings saved')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _host.dispose();
    _token.dispose();
    super.dispose();
  }

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(bodyCamControllerProvider(widget.deviceId));
    // The controller loads its stored connection asynchronously; fill the form once it has.
    if (!_filled && d.link != BodyCamLink.notConfigured) {
      _filled = true;
      _fill(d);
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCam());
    }
    final s = d.status;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: const Text('Camera settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _Header('Pairing & network'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner),
                  title: const Text('Scan camera QR again'),
                  subtitle: const Text('Updates this camera\'s pairing from its sticker'),
                  onTap: _rescan,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bluetooth),
                  title: const Text('Join phone hotspot / Wi-Fi'),
                  subtitle: Text(
                    s?.network.mode == 'AP+STA'
                        ? 'Saved: ${s!.network.staSsid}${s.network.staConnected ? ' (connected)' : ''}'
                        : 'Bluetooth setup, so your phone keeps internet',
                  ),
                  onTap: () => _push(HotspotSetupScreen(deviceId: widget.deviceId)),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.qr_code_2),
                  title: const Text('Share camera QR'),
                  subtitle: const Text('Let another phone connect'),
                  onTap: () => _push(ShareQrScreen(deviceId: widget.deviceId)),
                ),
                if (!d.connection.onCameraWifi && d.connection.apSsid.isNotEmpty) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.wifi_tethering),
                    title: const Text('Switch to camera Wi-Fi'),
                    subtitle: Text(d.connection.apSsid),
                    onTap: () => d.useCameraWifi(),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              'Connected via ${d.connection.onCameraWifi ? 'camera Wi-Fi' : 'shared network'} · ${d.connection.host}',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 24),
          const _Header('Manual connection'),
          TextField(
            controller: _host,
            decoration: const InputDecoration(labelText: 'Camera address'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _token,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'API token (from firmware secrets.h)'),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(onPressed: _saveConnection, child: const Text('Save & connect')),
          ),
          const SizedBox(height: 24),
          const _Header('Video'),
          if (s?.recording == true)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Stop recording to change video settings.', style: TextStyle(color: context.status.warn)),
            ),
          if (_cam == null)
            Text(_camError ?? (d.api == null ? 'Connect to the camera first.' : 'Loading…'))
          else ...[
            DropdownButtonFormField<String>(
              initialValue: _cam!.framesize,
              decoration: const InputDecoration(labelText: 'Resolution'),
              items: [for (final f in _cam!.framesizes) DropdownMenuItem(value: f, child: Text(_fsLabel(f)))],
              onChanged: (v) => setState(
                () => _cam = CameraSettings(framesize: v!, quality: _cam!.quality, fps: _cam!.fps, framesizes: _cam!.framesizes),
              ),
            ),
            const SizedBox(height: 16),
            Text('Frame rate: ${_cam!.fps} fps'),
            Slider(
              min: 5,
              max: 20,
              divisions: 15,
              value: _cam!.fps.clamp(5, 20).toDouble(),
              onChanged: (v) => setState(
                () =>
                    _cam = CameraSettings(framesize: _cam!.framesize, quality: _cam!.quality, fps: v.round(), framesizes: _cam!.framesizes),
              ),
            ),
            Text('JPEG quality: ${_cam!.quality} (lower = better, bigger files)'),
            Slider(
              min: 10,
              max: 30,
              divisions: 20,
              value: _cam!.quality.clamp(10, 30).toDouble(),
              onChanged: (v) => setState(
                () => _cam = CameraSettings(framesize: _cam!.framesize, quality: v.round(), fps: _cam!.fps, framesizes: _cam!.framesizes),
              ),
            ),
            Text(
              'Recommended for 8–10 h outdoor use: VGA, 10–12 fps, quality 12–15. '
              'Higher settings increase SD usage, heat and power draw.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: _saving || s?.recording == true ? null : _saveCam, child: const Text('Apply to camera')),
            ),
          ],
          const SizedBox(height: 24),
          const _Header('Device'),
          if (s != null) ...[
            _kv('Firmware', '${s.device} ${s.version}', muted),
            _kv('Uptime', '${s.uptimeSeconds ~/ 3600} h ${(s.uptimeSeconds % 3600) ~/ 60} min', muted),
            _kv('MicroSD', s.sdMounted ? '${s.sdFreeMB} MB free of ${s.sdTotalMB} MB' : 'not mounted', muted),
            _kv('Connected phones', '${s.clients}', muted),
            if (s.error.isNotEmpty) _kv('Last error', s.error, muted),
          ] else
            const Text('Not connected'),
        ],
      ),
    );
  }

  static String _fsLabel(String f) => switch (f) {
    'QVGA' => 'QVGA 320×240',
    'VGA' => 'VGA 640×480 (recommended)',
    'SVGA' => 'SVGA 800×600',
    'XGA' => 'XGA 1024×768',
    'HD' => 'HD 1280×720',
    _ => f,
  };

  Widget _kv(String k, String v, Color muted) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(
          width: 140,
          child: Text(k, style: TextStyle(color: muted)),
        ),
        Expanded(child: Text(v)),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700, letterSpacing: 1),
    ),
  );
}
