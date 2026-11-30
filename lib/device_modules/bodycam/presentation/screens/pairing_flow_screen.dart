import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/device/device_link.dart';
import '../../../../features/devices/domain/registered_device.dart';
import '../../data/camera_api.dart';
import '../../data/connection_store.dart';
import '../../domain/camera_status.dart';
import '../../domain/pairing_info.dart';
import '../../../../app/theme/tokens.dart';
import '../widgets/cam_kit.dart';
import 'qr_scan_screen.dart';

const bodyCamModuleId = 'devoarc.bodycam';

/// Builds the device record for a camera that answered /api/status with its token.
PairedDevice pairedDeviceFor(PairingInfo info, CameraStatus status) => PairedDevice(
  moduleId: bodyCamModuleId,
  name: 'BodyCam ${info.id.isEmpty ? info.ssid.split('-').last : info.id}',
  model: 'ESP32-CAM',
  hardwareId: info.ssid,
  transport: DeviceTransport.wifiAccessPoint,
  firmwareVersion: status.version.isEmpty ? null : status.version,
  secrets: {BodyCamConnectionStore.secretToken: info.token, BodyCamConnectionStore.secretApPassword: info.password},
);

enum _Step { intro, joining, verifying, manualJoin, failed }

/// Guided pairing: explanation → QR scan → join camera Wi-Fi → verify the camera answers with
/// its token → pop [PairedDevice]. A camera that never answered is not registered.
class BodyCamPairingFlow extends StatefulWidget {
  const BodyCamPairingFlow({super.key});

  @override
  State<BodyCamPairingFlow> createState() => _BodyCamPairingFlowState();
}

class _BodyCamPairingFlowState extends State<BodyCamPairingFlow> {
  _Step _step = _Step.intro;
  PairingInfo? _info;
  String? _error;

  @override
  void dispose() {
    // Do not leave the whole app bound to the camera AP after pairing.
    unawaited(NetworkBinder.release());
    super.dispose();
  }

  Future<void> _scan() async {
    final info = await Navigator.push<PairingInfo>(context, MaterialPageRoute(builder: (_) => const BodyCamQrScanScreen()));
    if (info == null || !mounted) return;
    _info = info;
    await _join();
  }

  Future<void> _join() async {
    final info = _info!;
    setState(() {
      _step = _Step.joining;
      _error = null;
    });
    final joined = await NetworkBinder.joinWifi(info.ssid, info.password);
    if (!mounted) return;
    if (!joined) {
      setState(() => _step = _Step.manualJoin);
      return;
    }
    await _verify();
  }

  Future<void> _verify() async {
    final info = _info!;
    setState(() {
      _step = _Step.verifying;
      _error = null;
    });
    final api = CameraApi(host: DeviceConnection.apHost, token: info.token);
    try {
      CameraStatus? status;
      Object? lastError;
      for (var i = 0; i < 4 && status == null; i++) {
        try {
          await NetworkBinder.routeFor(DeviceConnection.apHost);
          status = await api.status();
        } on CameraApiException catch (e) {
          if (e.statusCode == 401) {
            lastError = 'The camera rejected this QR code\'s token. Scan the sticker of this camera.';
            break;
          }
          lastError = e;
        } catch (e) {
          lastError = e;
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
      if (!mounted) return;
      if (status == null) {
        setState(() {
          _step = _Step.failed;
          _error = lastError is String
              ? lastError
              : 'The camera did not answer. Make sure it is powered on and your phone is connected to '
                    'Wi-Fi "${info.ssid}", then retry.';
        });
        return;
      }
      Navigator.of(context).pop(pairedDeviceFor(info, status));
    } finally {
      api.close();
    }
  }

  int get _stepIndex => switch (_step) {
    _Step.intro => 0,
    _Step.joining || _Step.manualJoin => 1,
    _Step.verifying || _Step.failed => 2,
  };

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add BodyCam'),
        bottom: CamSteps(steps: const ['Scan QR', 'Join Wi-Fi', 'Verify'], current: _stepIndex),
      ),
      body: CamScope(
        child: ListView(
          padding: const EdgeInsets.all(DaSpace.xl),
          children: [
            AnimatedSwitcher(
              duration: DaMotion.normal,
              child: KeyedSubtree(
                key: ValueKey(_step),
                child: switch (_step) {
                  _Step.intro => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: camAmber.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: camAmber.withValues(alpha: 0.5)),
                        ),
                        child: const Icon(Icons.videocam, color: camAmber, size: 30),
                      ),
                      const SizedBox(height: DaSpace.lg),
                      Text('Pair your BodyCam', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: DaSpace.lg),
                      const CamStep(1, 'Power the camera from the USB-C power bank.'),
                      const CamStep(2, 'Open the rear cover and find the QR sticker.'),
                      const CamStep(
                        3,
                        'Scan the "Scan in the app" code. Your phone asks to join the camera\'s Wi-Fi: approve it, '
                        'and stay connected without internet if asked.',
                      ),
                      const SizedBox(height: DaSpace.xl),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        onPressed: _scan,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Scan camera QR'),
                      ),
                      const SizedBox(height: DaSpace.lg),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.visibility_outlined, size: 18, color: muted),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'The camera is meant to be seen: its REC light is on whenever it records. '
                              'Use it only where recording is permitted.',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  _Step.joining || _Step.verifying => CamMessage(
                    busy: true,
                    icon: _step == _Step.joining ? Icons.wifi : Icons.verified_outlined,
                    title: _step == _Step.joining ? 'Joining camera Wi-Fi' : 'Checking the camera',
                    body: _step == _Step.joining
                        ? 'Approve the system prompt to join "${info?.ssid}".'
                        : 'Making sure the camera answers with this QR code\'s token.',
                  ),
                  _Step.manualJoin => CamMessage(
                    icon: Icons.wifi_find,
                    title: 'Join the camera Wi-Fi',
                    body:
                        'Your phone did not join automatically. Open Wi-Fi settings, join "${info?.ssid}" '
                        '(the password is on the sticker), then come back and tap Continue.',
                    actions: [
                      FilledButton(onPressed: _verify, child: const Text('Continue')),
                      const SizedBox(height: DaSpace.sm),
                      OutlinedButton(onPressed: _join, child: const Text('Try automatic join again')),
                    ],
                  ),
                  _Step.failed => CamMessage(
                    icon: Icons.error_outline,
                    color: Theme.of(context).colorScheme.error,
                    title: 'Could not reach the camera',
                    body: _error ?? '',
                    actions: [
                      FilledButton.icon(onPressed: _join, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                      const SizedBox(height: DaSpace.sm),
                      OutlinedButton(onPressed: _scan, child: const Text('Scan a different QR')),
                    ],
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
