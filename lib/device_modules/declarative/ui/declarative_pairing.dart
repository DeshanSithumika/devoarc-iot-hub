import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../features/devices/domain/registered_device.dart';
import '../../../features/modules/domain/module_manifest.dart';
import '../../orbitdrive/data/ble_transport.dart';
import '../declarative_providers.dart';
import '../spec/expr.dart';
import '../spec/frame_codec.dart';
import '../spec/runtime_spec.dart';
import 'module_icons.dart';

enum _Step { permission, scan, connecting }

/// Pairing for any declarative Bluetooth module: permission → devices advertising the module's
/// service and name prefix → connect once, decode the first status frame and check the module's
/// `pairing.require` conditions. Pops a [PairedDevice], or null when cancelled.
class DeclarativePairingFlow extends ConsumerStatefulWidget {
  const DeclarativePairingFlow({super.key, required this.manifest, required this.spec});
  final ModuleManifest manifest;
  final RuntimeSpec spec;

  /// How long to wait for a first frame from a device that only sends notifications.
  static const firstFrameTimeout = Duration(seconds: 4);

  @override
  ConsumerState<DeclarativePairingFlow> createState() => _DeclarativePairingFlowState();
}

class _DeclarativePairingFlowState extends ConsumerState<DeclarativePairingFlow> {
  _Step _step = _Step.permission;
  final Map<String, BleScanResult> _found = {};
  StreamSubscription<BleScanResult>? _scanSub;
  BleAdapterState _adapter = BleAdapterState.unknown;
  String? _error;
  bool _scanning = false;
  late final BleTransport _ble = ref.read(declarativeTransportProvider);

  RuntimeSpec get _spec => widget.spec;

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
    final perms = ref.read(blePermissionsProvider);
    final ok = ask ? await perms.request() : await perms.granted();
    if (!mounted) return;
    setState(() => _step = ok ? _Step.scan : _Step.permission);
    if (ok) await _startScan();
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
      if (!r.name.startsWith(_spec.transport.namePrefix) || !mounted) return;
      setState(() => _found[r.id] = r);
    });
    try {
      await _ble.startScan(_spec.transport.service);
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

  /// First decoded frame: a read where the module allows it, otherwise the first notification.
  Future<Map<String, Object?>> _firstFrame(String id) async {
    final values = <String, Object?>{};
    for (final f in _spec.inputs.where((f) => f.read)) {
      final v = FrameCodec.decode(f, await _ble.read(id, _spec.transport.service, f.characteristic));
      if (v != null) values.addAll(v);
    }
    if (values.isNotEmpty || _spec.inputs.isEmpty) return values;
    final got = Completer<Map<String, Object?>>();
    final subs = [
      for (final f in _spec.inputs.where((f) => f.notify))
        _ble.notifications(id, _spec.transport.service, f.characteristic).listen((b) {
          final v = FrameCodec.decode(f, b);
          if (v != null && !got.isCompleted) got.complete(v);
        }),
    ];
    try {
      return await got.future.timeout(DeclarativePairingFlow.firstFrameTimeout, onTimeout: () => values);
    } finally {
      for (final s in subs) {
        await s.cancel();
      }
    }
  }

  Future<void> _select(BleScanResult d) async {
    await _stopScan();
    setState(() {
      _step = _Step.connecting;
      _error = null;
    });
    try {
      await _ble.connect(d.id, timeout: Duration(milliseconds: _spec.transport.connectTimeoutMs));
      await _ble.discoverServices(d.id);
      final values = await _firstFrame(d.id);
      if (_spec.inputs.isNotEmpty && values.isEmpty) {
        throw DeviceLinkException('${d.name} did not answer like a ${widget.manifest.name}.');
      }
      for (final r in _spec.pairing.require) {
        if (!truthy(r.when.eval((n) => values[n]))) throw DeviceLinkException(r.message);
      }
      await _ble.disconnect(d.id);
      if (!mounted) return;
      Navigator.of(context).pop(
        PairedDevice(
          moduleId: widget.manifest.moduleId,
          name: d.name.isEmpty ? widget.manifest.name : d.name,
          model: widget.manifest.supportedDeviceModels.isEmpty ? widget.manifest.name : widget.manifest.supportedDeviceModels.first,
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
        _error = e is DeviceLinkException ? e.message : 'Could not connect. Move closer and try again.';
      });
      if (kDebugMode) debugPrint('pairing ${widget.manifest.moduleId}: $e');
      await _startScan();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Add ${widget.manifest.name}'),
        leading: IconButton(icon: const Icon(Icons.close), tooltip: 'Cancel', onPressed: () => Navigator.of(context).pop()),
      ),
      body: switch (_step) {
        _Step.permission => EmptyState(
          icon: Icons.bluetooth,
          title: 'Bluetooth permission',
          message: 'The app needs Bluetooth to find your ${widget.manifest.name} and control it.',
          action: FilledButton(onPressed: () => _checkPermission(ask: true), child: const Text('Allow Bluetooth')),
        ),
        _Step.connecting => const LoadingView(label: 'Connecting…'),
        _Step.scan => _scanBody(context),
      },
    );
  }

  Widget _scanBody(BuildContext context) {
    final adapterProblem = const {BleAdapterState.poweredOff, BleAdapterState.unauthorized, BleAdapterState.unsupported}.contains(_adapter);
    final list = _found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    return ListView(
      padding: const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.md, DaSpace.gutter, DaSpace.xxl),
      children: [
        if (_spec.pairing.instructions.isNotEmpty) ...[
          Text(_spec.pairing.instructions, style: context.text.bodyMedium),
          const SizedBox(height: DaSpace.lg),
        ],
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
        SectionHeader(_scanning ? 'Searching…' : 'Nearby devices', padding: const EdgeInsets.only(bottom: DaSpace.sm)),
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
                  Icon(moduleIcon(_spec.icon)),
                  const SizedBox(width: DaSpace.md),
                  Expanded(child: Text(d.name, style: context.text.titleSmall)),
                  Text('${d.rssi} dBm', style: context.text.labelSmall),
                  const SizedBox(width: DaSpace.sm),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
