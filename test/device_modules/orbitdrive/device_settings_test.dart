import 'package:flutter_test/flutter_test.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';

void main() {
  group('DeviceSettings eyes face / pop-ups / scrolling', () {
    test('firmware that reports "scroll" unlocks the new options and round-trips them', () {
      final s = DeviceSettings()..updateFromJson({'face': 2, 'popup': 2, 'popup_s': 15, 'scroll': false});
      expect(s.displayExtras, isTrue);
      expect(s.face, 2);
      expect(s.notifPopup, isFalse);
      expect(s.callPopup, isTrue);
      final cfg = s.toCfg();
      expect(cfg['face'], 2);
      expect(cfg['popup'], 2);
      expect(cfg['popup_s'], 15);
      expect(cfg['scroll'], false);
    });

    test('older firmware never receives face 2 or the new keys (it would reject the whole cfg)', () {
      final s = DeviceSettings()..updateFromJson({'face': 1, 'brightness': 50});
      expect(s.displayExtras, isFalse);
      s.face = 2;
      final cfg = s.toCfg();
      expect(cfg['face'], 1);
      expect(cfg.containsKey('popup'), isFalse);
      expect(cfg.containsKey('popup_s'), isFalse);
      expect(cfg.containsKey('scroll'), isFalse);
    });

    test('pop-up bitmask setters and range clamping', () {
      final s = DeviceSettings()..updateFromJson({'scroll': true, 'popup': 9, 'popup_s': 99});
      expect(s.popup, 3);
      expect(s.popupS, 30);
      s.notifPopup = false;
      expect(s.popup, 2);
      s.callPopup = false;
      expect(s.popup, 0);
      s.notifPopup = true;
      expect(s.popup, 1);
    });
  });
}
