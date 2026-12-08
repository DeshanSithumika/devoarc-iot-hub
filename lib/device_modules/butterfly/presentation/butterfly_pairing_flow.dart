import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../features/devices/domain/registered_device.dart';
import '../../orbitdrive/data/ble_transport.dart';
import '../butterfly_providers.dart';
import '../data/butterfly_protocol.dart';

enum _Step { permission, scan, connecting }

/// Pairing: Bluetooth permission → find butterflies advertising nearby → connect once and read a
/// valid status frame. Pops a [PairedDevice], or null when cancelled.
class ButterflyPairingFlow extends ConsumerStatefulWidget {
  const ButterflyPairingFlow({super.key});

  @override
  ConsumerState<ButterflyPairingFlow> createState() => _ButterflyPairingFlowState();
}

class _ButterflyPairingFlowState extends ConsumerState<ButterflyPairingFlow> {
  _Step _step = _Step.permission;
  final Map<String, BleScanResult> _found = {};
  StreamSubscription<BleScanResult>? _scanSub;
  BleAdapterState _adapter = BleAdapterState.unknown;
  String? _error;
  bool _scanning = false;
  late final BleTransport _ble = ref.read(butterflyTransportProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPermission());
  }

  @override
  void dispose() {
    unawaited(_stopScan());
    super.dispose();
  }

  Future<void> _checkPermission({bool ask = false}) async {
    final perms = ref.read(butterflyPermissionsProvider);
    final ok = ask ? await perms.request() : await perms.granted();
    if (!mounted) return;
    if (ok) {
      setState(() => _step = _Step.scan);
      await _startScan();
    } else {
      setState(() => _step = _Step.permission);
    }
  }

  Future<void> _startScan() async {
    _adapter = await _ble.currentAdapterState();
    if (!mounted) return;
    if (_adapter != BleAdapterState.ready && _adapter != BleAdapterState.unknown) {
      setState(() {});
      return;
    }
    _found.clear();
    await _scanSub?.cancel();
    _scanSub = _ble.scanResults.listen((r) {
      if (!r.name.startsWith(kButterflyNamePrefix) || !mounted) return;
      setState(() => _found[r.id] = r);
    });
    try {
      await _ble.startScan(ButterflyUuids.service);
      if (mounted) setState(() => _scanning = true);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not start a Bluetooth scan. Is Bluetooth on?');
    }
  }

  Future<void> _stopScan() async {
    await _scanSub?.cancel();
    _scanSub = null;
    if (_scanning) {
      _scanning = false;
      try {
        await _ble.stopScan();
      } catch (_) {}
    }
  }

  Future<void> _select(BleScanResult d) async {
    await _stopScan();
    setState(() {
      _step = _Step.connecting;
      _error = null;
    });
    try {
      await _ble.connect(d.id, timeout: const Duration(seconds: 12));
      await _ble.discoverServices(d.id);
      final status = ButterflyStatus.decode(await _ble.read(d.id, ButterflyUuids.service, ButterflyUuids.status));
      if (status == null) throw DeviceLinkException('This device did not answer like a DevoArc butterfly.');
      if (status.version != kButterflyProtocolVersion) {
        throw DeviceLinkException('The butterfly firmware speaks protocol ${status.version}; this app needs $kButterflyProtocolVersion. Update one of them.');
      }
      await _ble.disconnect(d.id);
      if (!mounted) return;
      Navigator.of(context).pop(
        PairedDevice(
          moduleId: kButterflyModuleId,
          name: d.name.isEmpty ? 'Bionic Butterfly' : d.name.replaceFirst('DevoArc ', ''),
          model: kButterflyModel,
          hardwareId: d.id,
          transport: DeviceTransport.ble,
        ),
      );
    } catch (e) {
      try {
        await _ble.disconnect(d.id);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _step = _Step.scan;
        _error = e is DeviceLinkException ? e.message : 'Could not connect. Move closer to the butterfly and try again.';
      });
      await _startScan();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add a butterfly'),
        leading: IconButton(icon: const Icon(Icons.close), tooltip: 'Cancel', onPressed: () => Navigator.of(context).pop()),
      ),
      body: switch (_step) {
        _Step.permission => EmptyState(
          icon: Icons.bluetooth,
          title: 'Bluetooth permission',
          message: 'The app needs Bluetooth to find your butterfly and fly it.',
          action: FilledButton(onPressed: () => _checkPermission(ask: true), child: const Text('Allow Bluetooth')),
        ),
        _Step.connecting => const LoadingView(),
        _Step.scan => _scanBody(context),
      },
    );
  }

  Widget _scanBody(BuildContext context) {
    final adapterProblem = _adapter == BleAdapterState.poweredOff || _adapter == BleAdapterState.unauthorized || _adapter == BleAdapterState.unsupported;
    final list = _found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    return ListView(
      padding: const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.md, DaSpace.gutter, DaSpace.xxl),
      children: [
        Text(
          'Switch the butterfly on. Its blue light blinks slowly while it waits for a controller.',
          style: context.text.bodyMedium,
        ),
        const SizedBox(height: DaSpace.lg),
        if (adapterProblem)
          InfoBanner(
            icon: Icons.bluetooth_disabled,
            tone: PillTone.warn,
            text: switch (_adapter) {
              BleAdapterState.poweredOff => 'Bluetooth is off. Turn it on, then scan again.',
              BleAdapterState.unauthorized => 'Bluetooth permission was not given.',
              _ => 'This phone has no Bluetooth LE.',
            },
            action: TextButton(onPressed: _startScan, child: const Text('Retry')),
          ),
        if (_error != null) ...[
          InfoBanner(icon: Icons.error_outline, tone: PillTone.error, text: _error!),
          const SizedBox(height: DaSpace.md),
        ],
        SectionHeader(_scanning ? 'Searching…' : 'Nearby butterflies', padding: const EdgeInsets.only(bottom: DaSpace.sm)),
        if (list.isEmpty && !adapterProblem)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: DaSpace.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
        for (final d in list)
          Padding(
            padding: const EdgeInsets.only(bottom: DaSpace.sm),
            child: DaCard(
              onTap: () => _select(d),
              semanticLabel: 'Pair ${d.name}',
              child: Row(
                children: [
                  const Icon(Icons.flutter_dash),
                  const SizedBox(width: DaSpace.md),
                  Expanded(child: Text(d.name, style: context.text.titleSmall)),
                  Text('${d.rssi} dBm', style: context.text.labelSmall),
                  const SizedBox(width: DaSpace.sm),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
        if (_scanning && list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: DaSpace.md),
            child: Text('Tap your butterfly. The four characters after its name match its MAC address.', style: context.text.bodySmall),
          ),
      ],
    );
  }
}
