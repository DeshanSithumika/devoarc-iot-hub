import 'package:devoarc_iot_hub/app/theme/app_theme.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/presentation/widgets/cam_kit.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/presentation/widgets/recording_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Software-only UI tests (no camera hardware).
void main() {
  Future<void> pump(WidgetTester t, Widget w) => t.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: Center(child: w)),
    ),
  );

  group('RecordingButton', () {
    testWidgets('idle: offers Start and sends the command on tap', (t) async {
      var taps = 0;
      await pump(t, RecordingButton(recording: false, enabled: true, busy: false, onPressed: () => taps++));
      expect(find.text('START RECORDING'), findsOneWidget);
      await t.tap(find.byType(InkWell));
      expect(taps, 1);
    });

    testWidgets('recording: offers Stop (state comes from the camera, not the tap)', (t) async {
      await pump(t, RecordingButton(recording: true, enabled: true, busy: false, onPressed: () {}));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('STOP RECORDING'), findsOneWidget);
    });

    testWidgets('busy: shows progress and ignores taps (no double commands)', (t) async {
      var taps = 0;
      await pump(t, RecordingButton(recording: false, enabled: true, busy: true, onPressed: () => taps++));
      expect(find.text('STARTING…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.tap(find.byType(InkWell));
      expect(taps, 0);
    });

    testWidgets('disabled: ignores taps', (t) async {
      var taps = 0;
      await pump(t, RecordingButton(recording: false, enabled: false, busy: false, onPressed: () => taps++));
      await t.tap(find.byType(InkWell));
      expect(taps, 0);
    });

    testWidgets('exposes an accessible button label', (t) async {
      final h = t.ensureSemantics();
      await pump(t, RecordingButton(recording: true, enabled: true, busy: false, onPressed: () {}));
      expect(find.bySemanticsLabel('Stop recording'), findsOneWidget);
      h.dispose();
    });
  });

  test('recording clock format', () {
    expect(camClock(5), '00:05');
    expect(camClock(125), '02:05');
    expect(camClock(3725), '1:02:05');
  });

  testWidgets('pairing steps announce progress', (t) async {
    final h = t.ensureSemantics();
    await pump(t, const CamSteps(steps: ['Scan QR', 'Join Wi-Fi', 'Verify'], current: 1));
    expect(find.bySemanticsLabel('Step 2 of 3: Join Wi-Fi'), findsOneWidget);
    h.dispose();
  });
}
