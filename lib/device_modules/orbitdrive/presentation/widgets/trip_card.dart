import 'package:material_ui/material_ui.dart';
import 'package:devoarc_iot_hub/app/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/section_card.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';

/// Trip computer card: distance, moving time, average and top speed, with start / pause / reset.
class TripCard extends ConsumerWidget {
  const TripCard({super.key});

  static String duration(int s) => '${s ~/ 3600}:${((s ~/ 60) % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(orbitTripProvider);
    final mph = ref.watch(orbitLinkProvider).deviceConfig['unit'] == 'mph';
    final k = mph ? 2.2369363 : 3.6;
    final dist = mph ? t.distM / 1609.344 : t.distM / 1000;
    return SectionCard(
      title: 'Trip',
      icon: Icons.route_outlined,
      trailing: t.active ? StatusPill('Recording', context.oc.ok) : (t.hasData ? StatusPill('Paused', context.oc.warn) : null),
      children: [
        Row(
          children: [
            _stat(context, dist.toStringAsFixed(dist < 100 ? 2 : 0), mph ? 'miles' : 'km', big: true),
            _stat(context, duration(t.movingS), 'moving'),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _stat(context, (t.avgMps * k).toStringAsFixed(0), 'avg ${mph ? 'mph' : 'km/h'}'),
            _stat(context, (t.maxMps * k).toStringAsFixed(0), 'top ${mph ? 'mph' : 'km/h'}'),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                icon: Icon(t.active ? Icons.pause : Icons.play_arrow),
                label: Text(t.active ? 'Pause' : (t.hasData ? 'Resume' : 'Start trip')),
                onPressed: () async {
                  if (t.active) {
                    await t.pause();
                  } else if (!await t.start() && context.mounted) {
                    toast(context, 'Trip needs GPS: allow location and turn it on');
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: t.hasData ? t.reset : null, child: const Text('Reset')),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Shown on the OrbitDrive Trip screen. Counted from phone GPS; may differ from the vehicle odometer.',
          style: TextStyle(color: context.oc.text2, fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _stat(BuildContext context, String v, String label, {bool big = false}) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          v,
          style: TextStyle(
            fontFamily: DaFonts.display,
            fontSize: big ? 36 : 24,
            fontWeight: FontWeight.w700,
            fontFeatures: DaFonts.tabular,
          ),
        ),
        Text(label, style: TextStyle(color: context.oc.text2, fontSize: 12)),
      ],
    ),
  );
}
