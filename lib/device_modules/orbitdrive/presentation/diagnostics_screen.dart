import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/section_card.dart';

/// SCREEN 6 - diagnostics: BLE signal, firmware, last connection, GPS accuracy, last data update, device status.
class DiagnosticsScreen extends ConsumerWidget {
  const DiagnosticsScreen({super.key});
  String _ago(DateTime? t) => t == null ? '-' : '${DateTime.now().difference(t).inSeconds}s ago';
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(orbitLinkProvider), gps = ref.watch(orbitGpsProvider);
    final st = l.deviceStatus, p = (st['power'] as Map?) ?? {}, d = (st['diag'] as Map?) ?? {}, link = (st['link'] as Map?) ?? {};
    return ListView(
      children: [
        SectionCard(
          title: 'Link',
          icon: Icons.bluetooth,
          trailing: IconButton(icon: const Icon(Icons.refresh), onPressed: l.refreshStatus),
          children: [
            KeyValue('Phase', l.phase.name),
            KeyValue('Signal (phone / device)', '${l.rssi ?? '-'} / ${link['rssi'] ?? '-'} dBm'),
            KeyValue('MTU', '${l.mtu}'),
            KeyValue('Last connection', l.lastConnected?.toLocal().toString().substring(0, 19) ?? '-'),
            KeyValue('Last data sent / received', '${_ago(l.lastTx)} / ${_ago(l.lastRx)}'),
            KeyValue('App protocol / device protocol', '$kProtocolVersion / ${l.fwInfo['proto'] ?? '-'}'),
            KeyValue('Firmware', '${l.fwInfo['fw'] ?? '-'} · ${l.fwInfo['board'] ?? '-'} · SDK ${l.fwInfo['sdk'] ?? '-'}'),
          ],
        ),
        SectionCard(
          title: 'GPS',
          icon: Icons.gps_fixed,
          children: [
            KeyValue('Running', '${gps.running}'),
            KeyValue('Horizontal accuracy', gps.latest == null ? '-' : '±${gps.latest!.accuracyM.toStringAsFixed(1)} m'),
            KeyValue('Fix age', gps.latest == null ? '-' : '${gps.latest!.ageS.toStringAsFixed(1)} s'),
          ],
        ),
        SectionCard(
          title: 'Device',
          icon: Icons.memory,
          children: [
            KeyValue('Battery', '${p['mv'] ?? '-'} mV · ${p['pct'] ?? '-'}% · ${p['state'] ?? '-'}'),
            KeyValue('Uptime', '${d['up_s'] ?? '-'} s'),
            KeyValue('Free heap (min)', '${d['heap'] ?? '-'} (${d['heap_min'] ?? '-'})'),
            KeyValue(
              'RX ok / rejected / frame errors / dropped',
              '${d['rx'] ?? '-'} / ${d['rx_err'] ?? '-'} / ${d['frame_err'] ?? '-'} / ${d['drop'] ?? '-'}',
            ),
            KeyValue('Worst loop time', '${d['loop_us_max'] ?? '-'} µs'),
            KeyValue('Last reset', '${d['reset'] ?? '-'}'),
          ],
        ),
        SectionCard(
          title: 'Log',
          icon: Icons.list_alt,
          children: [
            for (final e in l.log.take(25))
              Text('${e.t.toIso8601String().substring(11, 19)}  ${e.msg}', style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
          ],
        ),
      ],
    );
  }
}
