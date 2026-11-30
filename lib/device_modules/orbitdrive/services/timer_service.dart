import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/device_control.dart';

/// Countdown / parking timer. The device counts down and alarms by itself (works with the phone away);
/// the app mirrors the end time for display.
class TimerService extends ChangeNotifier {
  DateTime? endsAt;
  int totalS = 0;
  Timer? _tick;

  Duration? get left {
    final e = endsAt;
    if (e == null) return null;
    final d = e.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  Future<bool> start(DeviceControl ctl, int seconds) async {
    final ok = await ctl.command(OrbitCommand.timerStart, value: seconds);
    if (ok) {
      totalS = seconds;
      endsAt = DateTime.now().add(Duration(seconds: seconds));
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (left == Duration.zero) {
          _tick?.cancel();
          endsAt = null;
        }
        notifyListeners();
      });
      notifyListeners();
    }
    return ok;
  }

  Future<bool> cancel(DeviceControl ctl) async {
    final ok = await ctl.command(OrbitCommand.timerCancel);
    _tick?.cancel();
    endsAt = null;
    notifyListeners();
    return ok;
  }

  /// Stops mirroring (module deactivated). The device keeps its own countdown.
  void stop() {
    _tick?.cancel();
    endsAt = null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}
