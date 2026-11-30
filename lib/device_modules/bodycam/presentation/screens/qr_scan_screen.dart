import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../domain/pairing_info.dart';

/// Scans the camera's QR sticker (or a QR shared from another phone). Pops the parsed
/// [PairingInfo], or null on cancel. Also offers manual entry of the pairing link.
class BodyCamQrScanScreen extends StatefulWidget {
  const BodyCamQrScanScreen({super.key});

  @override
  State<BodyCamQrScanScreen> createState() => _BodyCamQrScanScreenState();
}

class _BodyCamQrScanScreenState extends State<BodyCamQrScanScreen> {
  final _scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _handled = false;
  String? _message;

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handled) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue ?? '';
      final info = PairingInfo.tryParse(raw);
      if (info == null) {
        if (raw.startsWith('WIFI:')) {
          setState(() => _message = 'That is the Wi-Fi QR. Scan the "Scan in the app" code instead.');
        }
        continue;
      }
      _handled = true;
      await _scanner.stop();
      if (mounted) Navigator.of(context).pop(info);
      return;
    }
  }

  Future<void> _manual() async {
    final ctrl = TextEditingController();
    final info = await showDialog<PairingInfo>(
      context: context,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: const Text('Enter pairing link'),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(hintText: 'devoarc-bodycam://pair?…', errorText: error),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final i = PairingInfo.tryParse(ctrl.text);
                  if (i == null) {
                    setLocal(() => error = 'Not a valid BodyCam pairing link');
                  } else {
                    Navigator.pop(ctx, i);
                  }
                },
                child: const Text('Use'),
              ),
            ],
          ),
        );
      },
    );
    ctrl.dispose();
    if (info != null && mounted) {
      _handled = true;
      await _scanner.stop();
      if (mounted) Navigator.of(context).pop(info);
    }
  }

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan camera QR'),
        actions: [TextButton(onPressed: _manual, child: const Text('Enter manually'))],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(controller: _scanner, onDetect: _onDetect),
                Center(
                  child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _message ??
                  'Point the camera at the "Scan in the app" QR code on the sticker inside the BodyCam cover, '
                      'or at a QR shared from another phone.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
