import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/device_control.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';

String mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Bottom sheet: parking / countdown timer presets. The OrbitDrive alarms by itself when time is up.
Future<void> showTimerSheet(BuildContext context) =>
    showModalBottomSheet(context: context, showDragHandle: true, backgroundColor: context.oc.bg2, builder: (ctx) => const _TimerSheet());

class _TimerSheet extends ConsumerWidget {
  const _TimerSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(orbitTimerProvider);
    final ctl = DeviceControl.of(ref);
    final left = timer.left;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Timer', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Parking meter, cooking, a break: the OrbitDrive counts down and flashes when time is up.',
              style: TextStyle(color: context.oc.text2),
            ),
            const SizedBox(height: 16),
            if (left != null) ...[
              Center(
                child: Text(
                  mmss(left),
                  style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: timer.totalS == 0 ? 0 : 1 - left.inSeconds / timer.totalS,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.stop),
                  label: const Text('Cancel timer'),
                  onPressed: () => timer.cancel(ctl),
                ),
              ),
            ] else ...[
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final m in const [1, 5, 10, 15, 30, 45, 60, 120])
                    ActionChip(
                      label: Text(m < 60 ? '$m min' : '${m ~/ 60} h'),
                      onPressed: ctl.available
                          ? () async {
                              final ok = await timer.start(ctl, m * 60);
                              if (context.mounted) {
                                toast(
                                  context,
                                  ok ? 'Timer started on OrbitDrive' : 'Not sent: ${ctl.lastRejection ?? 'OrbitDrive not connected'}',
                                );
                              }
                            }
                          : null,
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.edit, size: 16),
                    label: const Text('Custom'),
                    onPressed: ctl.available
                        ? () async {
                            final t = await showTimePicker(
                              context: context,
                              initialTime: const TimeOfDay(hour: 0, minute: 20),
                              helpText: 'Hours : minutes',
                              initialEntryMode: TimePickerEntryMode.input,
                              builder: (c, child) =>
                                  MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
                            );
                            if (t == null) return;
                            final s = (t.hour * 60 + t.minute) * 60;
                            if (s > 0) await timer.start(ctl, s);
                          }
                        : null,
                  ),
                ],
              ),
              if (!ctl.available)
                Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Connect the OrbitDrive first.', style: TextStyle(color: context.oc.warn)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
