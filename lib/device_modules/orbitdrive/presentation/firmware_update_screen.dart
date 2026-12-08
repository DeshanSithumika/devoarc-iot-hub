import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/section_card.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/firmware_update_service.dart';

/// Firmware update: choose the firmware (built into the hub, a file, or a link), then the OrbitDrive downloads
/// it from this phone over Wi-Fi, checks it and restarts into it.
class FirmwareUpdateScreen extends ConsumerStatefulWidget {
  const FirmwareUpdateScreen({super.key});
  @override
  ConsumerState<FirmwareUpdateScreen> createState() => _FirmwareUpdateScreenState();
}

class _FirmwareUpdateScreenState extends ConsumerState<FirmwareUpdateScreen> {
  final _url = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fw = ref.read(orbitFirmwareProvider);
      if (!fw.bundledChecked) fw.loadBundled();
    });
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  String _mb(int b) => '${(b / 1048576).toStringAsFixed(2)} MB';

  @override
  Widget build(BuildContext context) {
    final fw = ref.watch(orbitFirmwareProvider);
    ref.watch(orbitLinkProvider);
    final oc = context.oc;
    final img = fw.image, busy = fw.busy;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        SectionCard(
          title: 'OrbitDrive',
          icon: Icons.memory,
          children: [
            KeyValue('Installed firmware', fw.deviceVersion.isEmpty ? '-' : fw.deviceVersion),
            KeyValue('Board', fw.deviceBoard.isEmpty ? '-' : fw.deviceBoard),
            if (fw.bundled != null)
              KeyValue('In this app', '${fw.bundled!.version}${fw.bundledIsNewer ? '  (new)' : ''}', color: fw.bundledIsNewer ? oc.ok : null),
          ],
        ),
        const SectionLabel('1. Choose firmware'),
        SectionCard(
          title: 'Firmware file',
          icon: Icons.inventory_2_outlined,
          children: [
            if (fw.bundled != null)
              FilledButton.tonalIcon(
                onPressed: busy ? null : fw.useBundled,
                icon: const Icon(Icons.system_update_alt),
                label: Text('Use version ${fw.bundled!.version} from the app'),
              )
            else if (fw.bundledChecked)
              Text(
                'No firmware for this board is built into the app. Choose a .bin file or a download link.',
                style: TextStyle(color: oc.text2, fontSize: 13),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: busy ? null : fw.pickFile, icon: const Icon(Icons.folder_open), label: const Text('Choose .bin file on this phone')),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              enabled: !busy,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Or download from a link',
                hintText: 'https://…/firmware.bin',
                suffixIcon: IconButton(icon: const Icon(Icons.download), onPressed: busy ? null : () => fw.download(_url.text)),
              ),
              onSubmitted: busy ? null : fw.download,
            ),
            if (img != null) ...[
              const Divider(height: 24),
              KeyValue('Selected', img.source),
              KeyValue('Version', img.version),
              KeyValue('For board', img.board, color: fw.deviceBoard.isNotEmpty && img.board != fw.deviceBoard ? oc.err : null),
              KeyValue('Size', _mb(img.size)),
              KeyValue('SHA-256', '${img.sha256Hex.substring(0, 16)}…'),
            ],
          ],
        ),
        const SectionLabel('2. Install over Wi-Fi'),
        SectionCard(
          title: 'Update',
          icon: Icons.wifi,
          children: [
            Text(
              'The OrbitDrive joins its Wi-Fi (or this phone\'s hotspot) and downloads the firmware from this phone. '
              'Keep the app open and the OrbitDrive powered, ideally on USB. If anything goes wrong the current firmware stays installed.',
              style: TextStyle(color: oc.text2, fontSize: 13),
            ),
            const SizedBox(height: 10),
            if (!busy && fw.phase != FwPhase.done && fw.blocker != null && img != null)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(fw.blocker!, style: TextStyle(color: oc.warn))),
            if (busy || fw.phase == FwPhase.done || fw.phase == FwPhase.failed) _progress(context, fw),
            const SizedBox(height: 8),
            if (fw.phase == FwPhase.done || fw.phase == FwPhase.failed)
              OutlinedButton(onPressed: fw.reset, child: const Text('OK'))
            else
              FilledButton.icon(
                onPressed: busy || fw.blocker != null
                    ? null
                    : () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: Text('Install firmware ${img!.version}?'),
                            content: const Text('The OrbitDrive restarts when the update is installed. It takes about a minute.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Install')),
                            ],
                          ),
                        );
                        if (ok == true) await fw.start();
                      },
                icon: const Icon(Icons.system_update),
                label: const Text('Install update'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _progress(BuildContext context, FirmwareUpdateService fw) {
    final oc = context.oc;
    final (text, value, color) = switch (fw.phase) {
      FwPhase.starting => ('Sending the request…', null, oc.warn),
      FwPhase.wifi => ('OrbitDrive is joining Wi-Fi…', null, oc.warn),
      FwPhase.download => ('Downloading ${fw.devicePct}%', fw.devicePct / 100.0, oc.warn),
      FwPhase.verify => ('Checking the firmware…', 1.0, oc.warn),
      FwPhase.restarting => ('Installed. OrbitDrive is restarting…', null, oc.warn),
      FwPhase.done => ('Done. OrbitDrive runs ${fw.deviceVersion}.', 1.0, oc.ok),
      FwPhase.failed => (fw.error ?? 'Update failed.', 0.0, oc.err),
      FwPhase.idle => ('', 0.0, oc.text2),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fw.phase != FwPhase.failed) LinearProgressIndicator(value: value, color: color),
        const SizedBox(height: 6),
        Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
