import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/lan_client.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';

/// Sets (or turns off) the remote-control password. PBKDF2 runs on the phone; only salt + iteration count +
/// derived key go to the device, over the encrypted and bonded Bluetooth link.
class RemoteAccessSetupScreen extends ConsumerStatefulWidget {
  const RemoteAccessSetupScreen({super.key});
  @override
  ConsumerState<RemoteAccessSetupScreen> createState() => _RemoteAccessSetupScreenState();
}

class _RemoteAccessSetupScreenState extends ConsumerState<RemoteAccessSetupScreen> {
  final _p1 = TextEditingController(), _p2 = TextEditingController();
  bool _busy = false, _hide = true;

  String? get _problem {
    final p = _p1.text;
    if (p.length < 8) return 'Use at least 8 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(p) || !RegExp(r'[0-9]').hasMatch(p)) return 'Use letters and numbers.';
    if (p != _p2.text) return 'The two passwords do not match.';
    return null;
  }

  Future<void> _save() async {
    final l = ref.read(orbitLinkProvider), lan = ref.read(orbitLanProvider), w = ref.read(orbitDeviceWifiProvider);
    setState(() => _busy = true);
    final salt = LanCrypto.randomBytes(16);
    final key = await LanCrypto.deriveKey(_p1.text, salt, LanCrypto.iterations);
    final ok = await l.writeConfig({
      'v': 1,
      't': 'cfg',
      'lan': {'enabled': true, 'iter': LanCrypto.iterations, 'salt': LanCrypto.hex(salt), 'key': LanCrypto.hex(key)},
    });
    if (ok) {
      final host = w.ip ?? lan.host;
      if (host != null) await lan.saveCredential(LanCredential(host, LanCrypto.hex(salt), LanCrypto.iterations, LanCrypto.hex(key)));
      await lan.logout();
    }
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, ok ? 'Remote password set. Wi-Fi mode must be "Always on" for remote control.' : 'Not saved: device not connected');
    if (ok) Navigator.pop(context);
  }

  Future<void> _disable() async {
    final l = ref.read(orbitLinkProvider), lan = ref.read(orbitLanProvider);
    final ok = await l.writeConfig({
      'v': 1,
      't': 'cfg',
      'lan': {'enabled': false},
    });
    if (ok) {
      await lan.forgetCredential();
      await lan.logout();
    }
    if (!mounted) return;
    toast(context, ok ? 'Remote control turned off' : 'Not saved: device not connected');
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(orbitDeviceWifiProvider), l = ref.watch(orbitLinkProvider);
    final problem = _problem;
    return Scaffold(
      appBar: AppBar(title: const Text('Remote control password')),
      body: OrbitScope(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Anyone on the same Wi-Fi who knows this password can change the OrbitDrive\'s display settings, show messages and put it in standby. '
              'They cannot read notifications or change its Wi-Fi.',
              style: TextStyle(color: context.oc.text2),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _p1,
              obscureText: _hide,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'New password',
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _p2,
              obscureText: _hide,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Repeat password'),
            ),
            const SizedBox(height: 8),
            if (_p1.text.isNotEmpty && problem != null) Text(problem, style: TextStyle(color: context.oc.warn)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy || problem != null || !l.ready ? null : _save,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.lock),
              label: Text(_busy ? 'Securing…' : 'Save password'),
            ),
            if (w.remoteEnabled) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: l.ready ? _disable : null,
                icon: Icon(Icons.lock_open, color: context.oc.err),
                label: Text('Turn remote control off'),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'Your phone remembers a derived key in its secure keystore so you do not have to type the password every time.',
              style: TextStyle(color: context.oc.text2, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
