import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';

import '../../data/ble_provisioner.dart';
import '../bodycam_controller.dart';

/// Bluetooth setup: make the camera join the phone's hotspot (or a home Wi-Fi), so the
/// phone keeps its internet connection while using the camera.
class HotspotSetupScreen extends ConsumerStatefulWidget {
  const HotspotSetupScreen({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<HotspotSetupScreen> createState() => _HotspotSetupScreenState();
}

class _HotspotSetupScreenState extends ConsumerState<HotspotSetupScreen> {
  final _ssid = TextEditingController();
  final _pass = TextEditingController();
  bool _showPass = false;
  bool _working = false;
  final List<String> _steps = [];
  String? _error;
  String? _doneIp;

  BodyCamController get _device => ref.read(bodyCamControllerProvider(widget.deviceId));

  @override
  void dispose() {
    _ssid.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final device = _device;
    if (device.connection.token.isEmpty) {
      setState(() => _error = 'Pair with the camera first (scan its QR sticker).');
      return;
    }
    if (_ssid.text.trim().isEmpty) {
      setState(() => _error = 'Enter the hotspot / Wi-Fi name');
      return;
    }
    setState(() {
      _working = true;
      _error = null;
      _doneIp = null;
      _steps.clear();
    });
    try {
      final r = await BleProvisioner(onStep: (s) => mounted ? setState(() => _steps.add(s)) : null)
          .join(token: device.connection.token, ssid: _ssid.text.trim(), password: _pass.text, cameraApSsid: device.connection.apSsid);
      if (!mounted) return;
      setState(() {
        _doneIp = r.ip;
        _steps.add('Joined. Camera address: ${r.ip}. It restarts in a few seconds…');
      });
      await Future<void>.delayed(const Duration(seconds: 6));
      await device.useSharedNetwork(r.ip);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _forget() async {
    final device = _device;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (device.api != null && device.link == BodyCamLink.connected) {
        await device.api!.forgetNetwork();
      } else {
        await BleProvisioner(onStep: (s) => mounted ? setState(() => _steps.add(s)) : null)
            .forget(token: device.connection.token, cameraApSsid: device.connection.apSsid);
      }
      await device.updateConnection(device.connection.copyWith(staIp: ''));
      messenger.showSnackBar(const SnackBar(content: Text('Camera will use only its own Wi-Fi')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = ref.watch(bodyCamControllerProvider(widget.deviceId));
    final net = device.status?.network;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final hint = Platform.isIOS
        ? 'iPhone: Settings → Personal Hotspot → turn on "Allow Others to Join" and '
              '"Maximize Compatibility" (the camera needs 2.4 GHz). The name is your iPhone\'s name.'
        : 'Android: Settings → Hotspot & tethering → Wi-Fi hotspot. Use the 2.4 GHz band.';
    return Scaffold(
      appBar: AppBar(title: const Text('Join phone hotspot / Wi-Fi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (net != null && net.mode == 'AP+STA')
            Card(
              child: ListTile(
                leading: Icon(net.staConnected ? Icons.wifi : Icons.wifi_off),
                title: Text('Saved network: ${net.staSsid}'),
                subtitle: Text(net.staConnected ? 'Connected · ${net.staIp}' : 'Not in range'),
                trailing: TextButton(onPressed: _working ? null : _forget, child: const Text('Forget')),
              ),
            ),
          const SizedBox(height: 8),
          const Text(
            'Uses Bluetooth once to send your hotspot details to the camera. After that the camera '
            'joins your hotspot automatically whenever it is on, and keeps its own Wi-Fi as a backup.',
          ),
          const SizedBox(height: 16),
          _Step(n: 1, text: 'Turn on your phone\'s hotspot. $hint'),
          const _Step(
            n: 2,
            text:
                'Hold the camera\'s record button for 2 seconds (not while recording). The REC light '
                'starts triple-blinking: Bluetooth setup is open for 3 minutes.',
          ),
          const _Step(n: 3, text: 'Enter the hotspot name and password, then send.'),
          const SizedBox(height: 8),
          TextField(
            controller: _ssid,
            decoration: const InputDecoration(labelText: 'Hotspot / Wi-Fi name'),
            enabled: !_working,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _pass,
            obscureText: !_showPass,
            enabled: !_working,
            decoration: InputDecoration(
              labelText: 'Password',
              suffixIcon: IconButton(
                tooltip: _showPass ? 'Hide password' : 'Show password',
                icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showPass = !_showPass),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _working ? null : _send,
            icon: _working
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.bluetooth),
            label: const Text('Send to camera'),
          ),
          const SizedBox(height: 16),
          for (final s in _steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(Icons.check, size: 16, color: muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(s, style: TextStyle(color: muted)),
                  ),
                ],
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: context.status.warn)),
            ),
          if (_doneIp != null && !_working)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ),
          const SizedBox(height: 24),
          Text(
            'Your hotspot password is encrypted with this camera\'s key before it is sent over Bluetooth, '
            'and only a phone paired with this camera can change its network.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String text;
  const _Step({required this.n, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(radius: 12, child: Text('$n', style: const TextStyle(fontSize: 12))),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
