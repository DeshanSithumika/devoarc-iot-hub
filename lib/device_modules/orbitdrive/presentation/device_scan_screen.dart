import 'package:devoarc_iot_hub/app/theme/tokens.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_transport.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Pairing step 2 - device discovery: name and signal strength of OrbitDrives advertising nearby.
class DeviceScanScreen extends ConsumerStatefulWidget {
  const DeviceScanScreen({super.key, required this.onSelect, this.onCancel, this.stepper});
  final void Function(BleScanResult device) onSelect;
  final VoidCallback? onCancel;
  final PreferredSizeWidget? stepper;
  @override
  ConsumerState<DeviceScanScreen> createState() => _DeviceScanScreenState();
}

class _DeviceScanScreenState extends ConsumerState<DeviceScanScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(orbitDiscoveryProvider).start());
  }

  @override
  void deactivate() {
    ref.read(orbitDiscoveryProvider).stop();
    super.deactivate();
  }

  String _adapter(BleAdapterState s) => switch (s) {
    BleAdapterState.poweredOff => 'Bluetooth is off',
    BleAdapterState.unauthorized => 'Bluetooth permission not given',
    BleAdapterState.unsupported => 'This phone has no Bluetooth LE',
    _ => 'Bluetooth not ready',
  };

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(orbitDiscoveryProvider);
    final link = ref.watch(orbitLinkProvider);
    final adapterProblem = link.status != BleAdapterState.ready && link.status != BleAdapterState.unknown;
    final found = d.sorted;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find OrbitDrive'),
        leading: widget.onCancel == null ? null : IconButton(icon: const Icon(Icons.close), tooltip: 'Cancel', onPressed: widget.onCancel),
        bottom: widget.stepper,
      ),
      body: OrbitScope(
        child: Column(
          children: [
            if (adapterProblem)
              Card(
                color: context.oc.warn.withValues(alpha: 0.10),
                child: ListTile(
                  leading: Icon(Icons.bluetooth_disabled, color: context.oc.warn),
                  title: Text(_adapter(link.status)),
                  subtitle: const Text('Turn on Bluetooth and allow the permission.'),
                ),
              ),
            if (d.error != null)
              Card(
                color: context.oc.err.withValues(alpha: 0.10),
                child: ListTile(
                  leading: Icon(Icons.error_outline, color: context.oc.err),
                  title: Text(d.error!),
                ),
              ),
            Expanded(
              child: found.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        child: d.scanning
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const PulseRings(icon: Icons.bluetooth_searching),
                                  const SizedBox(height: DaSpace.xl),
                                  Text('Searching nearby…', style: Theme.of(context).textTheme.titleLarge),
                                  const SizedBox(height: DaSpace.sm),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: DaSpace.xxl),
                                    child: Text(
                                      'Keep the OrbitDrive switched on and close to your phone.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: context.oc.text2),
                                    ),
                                  ),
                                ],
                              )
                            : OrbitMessage(
                                icon: Icons.search_off,
                                title: 'No OrbitDrive found',
                                body: 'Make sure it is switched on, within a few metres, and not connected to another phone.',
                                actions: [
                                  FilledButton.icon(onPressed: d.start, icon: const Icon(Icons.refresh), label: const Text('Search again')),
                                ],
                              ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(top: DaSpace.sm),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
                          child: Row(
                            children: [
                              Expanded(child: Text('${found.length} FOUND', style: Theme.of(context).textTheme.labelSmall)),
                              if (d.scanning)
                                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                              else
                                TextButton.icon(
                                  onPressed: d.start,
                                  icon: const Icon(Icons.refresh, size: 18),
                                  label: const Text('Scan again'),
                                ),
                            ],
                          ),
                        ),
                        for (final dev in found)
                          Card(
                            child: ListTile(
                              minVerticalPadding: 14,
                              leading: const OrbitBadge(size: 40),
                              title: Text(dev.name.isEmpty ? 'OrbitDrive' : dev.name, style: Theme.of(context).textTheme.titleMedium),
                              subtitle: Row(
                                children: [
                                  SignalBars(dev.rssi, size: 13),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${SignalBars.quality(dev.rssi)} · ${dev.rssi} dBm',
                                    style: const TextStyle(fontFeatures: DaFonts.tabular),
                                  ),
                                ],
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                d.stop();
                                widget.onSelect(dev);
                              },
                            ),
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.pin_outlined, size: 18, color: context.oc.text2),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'On first connection your phone asks for a pairing code: type the 6 digits shown on the OrbitDrive.',
                      style: TextStyle(color: context.oc.text2, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
