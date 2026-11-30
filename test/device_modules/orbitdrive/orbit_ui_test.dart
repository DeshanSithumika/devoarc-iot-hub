import 'package:devoarc_iot_hub/app/theme/app_theme.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/dashboard_screen.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Software-only UI tests (no Bluetooth, no GPS hardware).
void main() {
  final now = DateTime(2026, 11, 30, 12);
  SpeedSample fix(double mps, {int ageS = 0}) => SpeedSample(
    mps: mps,
    accuracyM: 5,
    fixTime: now.subtract(Duration(seconds: ageS)),
  );

  Future<void> pump(WidgetTester t, Widget w) => t.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: SingleChildScrollView(child: w)),
    ),
  );

  group('speed freshness (device rule: stale after 3 s)', () {
    test('off / waiting / live / stale', () {
      expect(speedFreshness(running: false, sample: fix(10), now: now), Freshness.off);
      expect(speedFreshness(running: true, sample: null, now: now), Freshness.waiting);
      expect(
        speedFreshness(
          running: true,
          sample: SpeedSample(mps: null, accuracyM: 0, fixTime: now),
          now: now,
        ),
        Freshness.waiting,
      );
      expect(speedFreshness(running: true, sample: fix(10, ageS: 2), now: now), Freshness.live);
      expect(speedFreshness(running: true, sample: fix(10, ageS: 4), now: now), Freshness.stale);
    });
  });

  group('SpeedCard', () {
    SpeedCard card({required SpeedSample? s, bool running = true, bool mph = false}) =>
        SpeedCard(running: running, enabled: running, sample: s, mph: mph, onToggle: (_) {}, now: now);

    testWidgets('live fix shows km/h value and Live badge', (t) async {
      await pump(t, card(s: fix(10)));
      expect(find.text('36'), findsOneWidget);
      expect(find.text('km/h'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
    });

    testWidgets('old fix is marked Stale with its age, never shown as live', (t) async {
      await pump(t, card(s: fix(10, ageS: 7)));
      expect(find.text('Stale'), findsOneWidget);
      expect(find.text('Live'), findsNothing);
      expect(find.text('No new GPS fix for 7 s'), findsOneWidget);
    });

    testWidgets('uses the device unit (mph)', (t) async {
      await pump(t, card(s: fix(10), mph: true));
      expect(find.text('22'), findsOneWidget);
      expect(find.text('mph'), findsOneWidget);
    });

    testWidgets('GPS off shows a dash and Off', (t) async {
      await pump(t, card(s: null, running: false));
      expect(find.text('–'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('GPS is off'), findsOneWidget);
    });

    testWidgets('no fix yet shows Waiting', (t) async {
      await pump(t, card(s: null));
      expect(find.text('Waiting'), findsOneWidget);
    });
  });

  test('signal bars thresholds', () {
    expect(SignalBars.bars(null), 0);
    expect(SignalBars.bars(-50), 4);
    expect(SignalBars.bars(-65), 3);
    expect(SignalBars.bars(-80), 2);
    expect(SignalBars.bars(-95), 1);
    expect(SignalBars.quality(-65), 'Good');
  });

  testWidgets('step indicator announces the current step', (t) async {
    final h = t.ensureSemantics();
    await pump(t, const StepIndicator(steps: ['Permissions', 'Find', 'Connect', 'Pair'], current: 2));
    expect(find.bySemanticsLabel('Step 3 of 4: Connect'), findsOneWidget);
    h.dispose();
  });
}
