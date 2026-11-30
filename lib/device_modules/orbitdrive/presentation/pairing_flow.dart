import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/device/device_link.dart';
import '../../../features/devices/domain/registered_device.dart';
import '../data/ble_manager.dart';
import '../data/ble_transport.dart';
import '../orbit_providers.dart';
import 'device_scan_screen.dart';
import 'permissions_screen.dart';
import 'widgets/orbit_palette.dart';
import 'widgets/ui_kit.dart';

enum _Step { permissions, scan, connect }

/// Guided OrbitDrive pairing: permissions → scan → connect → LE Secure Connections passkey entry.
/// Pops a [PairedDevice] once the encrypted link is ready, or null when cancelled.
class OrbitPairingFlow extends ConsumerStatefulWidget {
  const OrbitPairingFlow({super.key});

  /// Give up waiting for connection + passkey entry after this long.
  static const timeout = Duration(seconds: 90);

  @override
  ConsumerState<OrbitPairingFlow> createState() => _OrbitPairingFlowState();
}

class _OrbitPairingFlowState extends ConsumerState<OrbitPairingFlow> {
  _Step _step = _Step.permissions;
  BleScanResult? _target;
  Timer? _timeout;
  String? _error;
  bool _done = false;
  late final OrbitServices _services;

  @override
  void initState() {
    super.initState();
    _services = ref.read(orbitServicesProvider);
    _services.pairingInProgress = true;
    unawaited(_services.start());
    unawaited(
      _services.permissions.refresh().then((_) {
        if (mounted && _services.permissions.bluetooth && _step == _Step.permissions) setState(() => _step = _Step.scan);
      }),
    );
    _services.link.addListener(_onLink);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _services.link.removeListener(_onLink);
    _services.pairingInProgress = false;
    super.dispose();
  }

  void _connect(BleScanResult d) {
    _target = d;
    _error = null;
    _timeout?.cancel();
    _timeout = Timer(OrbitPairingFlow.timeout, () {
      if (!mounted || _done) return;
      unawaited(_services.link.disconnect());
      setState(
        () => _error =
            'Pairing did not finish in time. Check that the OrbitDrive shows a code and that you typed it into the '
            'phone\'s pairing request, then try again.',
      );
    });
    _services.activeDevice = null;
    _services.link.connect(d.id, d.name.isEmpty ? 'OrbitDrive' : d.name);
    setState(() => _step = _Step.connect);
  }

  void _onLink() {
    final l = _services.link;
    final t = _target;
    if (_done || t == null || l.deviceId != t.id || l.phase != LinkPhase.ready) return;
    _done = true;
    _timeout?.cancel();
    final fw = l.fwInfo;
    Navigator.of(context).pop(
      PairedDevice(
        moduleId: kOrbitModuleId,
        name: l.deviceName ?? 'OrbitDrive',
        model: (fw['board'] as String?)?.isNotEmpty == true ? fw['board'] as String : 'OrbitDrive',
        hardwareId: t.id,
        transport: DeviceTransport.ble,
        firmwareVersion: fw['fw'] as String?,
      ),
    );
  }

  Future<void> _cancel() async {
    _timeout?.cancel();
    if (_step == _Step.connect && !_done) {
      await _services.link.disconnect();
      unawaited(_services.connectRegistered()); // back to the OrbitDrive the user already had, if any
    }
    if (mounted) Navigator.of(context).pop();
  }

  PreferredSizeWidget _stepper(int i) => PreferredSize(
    preferredSize: const Size.fromHeight(46),
    child: StepIndicator(steps: const ['Permissions', 'Find', 'Connect', 'Pair'], current: i),
  );

  @override
  Widget build(BuildContext context) {
    final pairing = ref.watch(orbitLinkProvider).phase == LinkPhase.pairing;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_cancel());
      },
      child: switch (_step) {
        _Step.permissions => PermissionsScreen(
          onContinue: () => setState(() => _step = _Step.scan),
          onCancel: _cancel,
          stepper: _stepper(0),
        ),
        _Step.scan => DeviceScanScreen(onSelect: _connect, onCancel: _cancel, stepper: _stepper(1)),
        _Step.connect => _ConnectStep(
          stepper: _stepper(pairing ? 3 : 2),
          target: _target!,
          error: _error,
          onRetry: () => _connect(_target!),
          onCancel: _cancel,
          onOther: () => setState(() {
            _timeout?.cancel();
            unawaited(_services.link.disconnect());
            _error = null;
            _step = _Step.scan;
          }),
        ),
      },
    );
  }
}

class _ConnectStep extends ConsumerWidget {
  const _ConnectStep({
    required this.stepper,
    required this.target,
    required this.error,
    required this.onRetry,
    required this.onCancel,
    required this.onOther,
  });
  final PreferredSizeWidget stepper;
  final BleScanResult target;
  final String? error;
  final VoidCallback onRetry, onCancel, onOther;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(orbitLinkProvider);
    final pairing = l.phase == LinkPhase.pairing;
    final (title, body) = switch (l.phase) {
      LinkPhase.pairing => (
        'Enter the pairing code',
        'Your phone shows a Bluetooth pairing request. Type the 6-digit code shown on the OrbitDrive screen.',
      ),
      LinkPhase.ready => ('Paired', 'Finishing…'),
      LinkPhase.failed ||
      LinkPhase.reconnecting => ('Trying again…', l.lastError ?? 'The connection dropped. Keep the OrbitDrive close to the phone.'),
      _ => ('Connecting…', 'Keep the OrbitDrive switched on and close to the phone.'),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(target.name.isEmpty ? 'OrbitDrive' : target.name),
        leading: IconButton(icon: const Icon(Icons.close), tooltip: 'Cancel', onPressed: onCancel),
        bottom: stepper,
      ),
      body: SafeArea(
        child: OrbitScope(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                if (error == null) ...[
                  Center(
                    child: PulseRings(icon: pairing ? Icons.pin_outlined : Icons.bluetooth, active: !pairing),
                  ),
                  const SizedBox(height: 28),
                  Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.oc.text2, height: 1.4),
                  ),
                  if (pairing) ...[
                    const SizedBox(height: 20),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: context.oc.bg3,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.oc.line),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.trip_origin, size: 18, color: context.oc.accent),
                            const SizedBox(width: 8),
                            Text('Code is on the OrbitDrive display', style: TextStyle(color: context.oc.text2)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ] else
                  OrbitMessage(icon: Icons.error_outline, color: context.oc.err, title: 'Pairing failed', body: error!),
                const Spacer(),
                if (error != null) FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: onOther, child: const Text('Choose another device')),
                const SizedBox(height: 12),
                Text(
                  'If pairing keeps failing: remove the OrbitDrive in the phone\'s Bluetooth settings and use "Forget phone" on the device.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.oc.text2, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
