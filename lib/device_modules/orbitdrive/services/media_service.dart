import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/media_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/native_bridge.dart';

/// Now-playing info and controls via Android MediaSession (needs notification access). iOS: not available
/// to third-party apps (docs/11_IOS_INTEGRATION.md).
class MediaService extends ChangeNotifier {
  StreamSubscription<dynamic>? _sub;
  MediaData current = const MediaData();

  void start() {
    if (!NativeBridge.supported || _sub != null) return;
    _sub = NativeBridge.media.receiveBroadcastStream().listen((e) {
      final m = MediaData.fromMap(e as Map);
      if (m != current) {
        current = m;
        notifyListeners();
      }
    });
  }

  Future<bool> playPause() => NativeBridge.mediaCommand('play_pause');
  Future<bool> next() => NativeBridge.mediaCommand('next');
  Future<bool> previous() => NativeBridge.mediaCommand('previous');

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
