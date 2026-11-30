import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';

import 'package:qr_flutter/qr_flutter.dart';

import '../bodycam_controller.dart';

/// Show the camera's QR codes so another phone can connect:
///   * App pairing — another phone with DevoArc IoT Hub scans it (Wi-Fi + token).
///   * Wi-Fi only  — any phone camera app joins the camera's Wi-Fi.
class ShareQrScreen extends ConsumerStatefulWidget {
  const ShareQrScreen({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<ShareQrScreen> createState() => _ShareQrScreenState();
}

class _ShareQrScreenState extends ConsumerState<ShareQrScreen> {
  bool _appQr = true;

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(bodyCamControllerProvider(widget.deviceId)).pairingInfo;
    return Scaffold(
      appBar: AppBar(title: const Text('Share camera')),
      body: info == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Pair with the camera using its QR sticker first.', textAlign: TextAlign.center),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('App pairing'), icon: Icon(Icons.phone_android)),
                    ButtonSegment(value: false, label: Text('Wi-Fi only'), icon: Icon(Icons.wifi)),
                  ],
                  selected: {_appQr},
                  onSelectionChanged: (s) => setState(() => _appQr = s.first),
                ),
                const SizedBox(height: 24),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                    child: QrImageView(data: _appQr ? info.toUri() : info.toWifiQr(), size: 260, backgroundColor: Colors.white),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _appQr
                      ? 'On the other phone: DevoArc IoT Hub → Devices → Add device → BodyCam → Scan camera QR.'
                      : 'On the other phone: open the camera app and point it at the code to join "${info.ssid}".',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Wi-Fi: ${info.ssid}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                Text(
                  'Only share with people you trust: the app pairing code lets them control the camera, '
                  'and download or delete recordings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.status.warn, fontSize: 12),
                ),
              ],
            ),
    );
  }
}
