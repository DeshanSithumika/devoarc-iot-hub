import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/tokens.dart';
import '../../../../features/devices/data/device_repository.dart';
import '../../../../features/devices/domain/registered_device.dart';
import '../../domain/camera_status.dart';
import '../bodycam_controller.dart';
import '../widgets/cam_kit.dart';
import '../widgets/mjpeg_view.dart';
import '../widgets/recording_button.dart';
import '../widgets/status_indicator.dart';
import 'preview_screen.dart';
import 'recordings_screen.dart';
import 'settings_screen.dart';

/// Device home for one registered camera: preview, recording control and status.
class BodyCamHomeScreen extends ConsumerStatefulWidget {
  const BodyCamHomeScreen({super.key, required this.device});
  final RegisteredDevice device;

  @override
  ConsumerState<BodyCamHomeScreen> createState() => _BodyCamHomeScreenState();
}

class _BodyCamHomeScreenState extends ConsumerState<BodyCamHomeScreen> {
  // Preview is opt-in: it competes with SD writes on the ESP32-CAM.
  bool _showPreview = false;

  String get _id => widget.device.id;

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final device = ref.watch(bodyCamControllerProvider(_id));
    final name = ref.watch(deviceProvider(_id)).value?.name ?? widget.device.name;
    final s = device.status;
    final connected = device.link == BodyCamLink.connected && s != null;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: ModalRoute.of(context)?.canPop ?? false ? 0 : DaSpace.gutter,
        title: Row(
          children: [
            const _CamGlyph(size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                  Text('BodyCam', style: context.text.labelSmall?.copyWith(letterSpacing: 0.4)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Recordings',
            icon: const Icon(Icons.video_library_outlined),
            onPressed: connected ? () => _push(RecordingsScreen(deviceId: _id)) : null,
          ),
          IconButton(
            tooltip: 'Camera settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _push(BodyCamSettingsScreen(deviceId: _id)),
          ),
        ],
      ),
      body: CamScope(
        child: RefreshIndicator(
          onRefresh: device.refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.sm, DaSpace.gutter, DaSpace.xxl),
            children: [
              Row(
                children: [
                  StatusIndicator(device: device),
                  const Spacer(),
                  if (s?.recording == true)
                    Semantics(
                      label: 'Recording time ${camClock(s!.sessionSeconds)}',
                      child: Text(
                        camClock(s.sessionSeconds),
                        style: TextStyle(
                          fontFamily: DaFonts.display,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          fontFeatures: DaFonts.tabular,
                          color: recRed(context),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: DaSpace.lg),
              if (device.link == BodyCamLink.connecting && s == null)
                const _LoadingSkeleton()
              else if (!connected)
                _ConnectHelp(
                  device: device,
                  onSettings: () => _push(BodyCamSettingsScreen(deviceId: _id)),
                )
              else ...[
                _previewCard(device, s),
                const SizedBox(height: DaSpace.xl),
                Center(
                  child: RecordingButton(
                    recording: s.recording,
                    enabled: !s.isError || s.state == 'ERROR_SD',
                    busy: device.busy,
                    onPressed: device.toggleRecording,
                  ),
                ),
                if (device.lastError != null) ...[
                  const SizedBox(height: DaSpace.md),
                  _Banner(icon: Icons.warning_amber_rounded, color: context.status.warn, text: device.lastError!),
                ],
                const SizedBox(height: DaSpace.xl),
                Text('CAMERA', style: context.text.labelSmall),
                const SizedBox(height: DaSpace.sm),
                _StatusGrid(status: s),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _previewCard(BodyCamController device, CameraStatus s) {
    final red = recRed(context);
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(DaRadius.lg),
          border: Border.all(color: s.recording ? red.withValues(alpha: 0.7) : context.colors.outlineVariant, width: s.recording ? 2 : 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(DaRadius.lg - 1),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_showPreview)
                GestureDetector(
                  onTap: () => _push(PreviewScreen(api: device.api!)),
                  child: ColoredBox(
                    color: Colors.black,
                    child: MjpegView(api: device.api!),
                  ),
                )
              else
                ColoredBox(
                  color: const Color(0xFF05090F),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.videocam_outlined, size: 44, color: Colors.white54),
                        const SizedBox(height: DaSpace.md),
                        FilledButton.tonalIcon(
                          onPressed: () => setState(() => _showPreview = true),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Show live preview'),
                        ),
                        const SizedBox(height: DaSpace.sm),
                        const Text('Preview shares the camera with recording', style: TextStyle(color: Colors.white54, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              if (s.recording)
                Positioned(
                  top: 10,
                  left: 10,
                  child: _Overlay(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: red, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'REC',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            fontFeatures: DaFonts.tabular,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                bottom: 10,
                left: 10,
                child: _Overlay(
                  child: Text('${s.framesize} · ${s.targetFps} fps', style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ),
              if (_showPreview)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Full screen',
                        icon: const Icon(Icons.fullscreen, color: Colors.white),
                        onPressed: () => _push(PreviewScreen(api: device.api!)),
                      ),
                      IconButton(
                        tooltip: 'Hide preview',
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => setState(() => _showPreview = false),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CamGlyph extends StatelessWidget {
  const _CamGlyph({this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: camAmber.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(size * 0.3),
      border: Border.all(color: camAmber.withValues(alpha: 0.5)),
    ),
    child: Icon(Icons.videocam, size: size * 0.55, color: camAmber, semanticLabel: 'BodyCam'),
  );
}

class _Overlay extends StatelessWidget {
  const _Overlay({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(8)),
    child: child,
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(DaSpace.md),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(DaRadius.md),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: DaSpace.md),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _LoadingSkeleton extends StatelessWidget {
  const _LoadingSkeleton();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Connecting to the camera',
    child: const Column(
      children: [
        AspectRatio(aspectRatio: 4 / 3, child: CamSkeleton()),
        SizedBox(height: DaSpace.xl),
        Center(child: CircularProgressIndicator()),
        SizedBox(height: DaSpace.xl),
        CamSkeleton(height: 56),
        SizedBox(height: DaSpace.sm),
        CamSkeleton(height: 56),
      ],
    ),
  );
}

class _ConnectHelp extends StatelessWidget {
  final BodyCamController device;
  final VoidCallback onSettings;
  const _ConnectHelp({required this.device, required this.onSettings});

  @override
  Widget build(BuildContext context) {
    final unauthorized = device.link == BodyCamLink.unauthorized;
    final ssid = device.connection.apSsid;
    final color = unauthorized ? context.status.warn : context.colors.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(DaSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
                  child: Icon(unauthorized ? Icons.key_off_outlined : Icons.wifi_find, color: color),
                ),
                const SizedBox(width: DaSpace.md),
                Expanded(
                  child: Text(
                    unauthorized ? 'The camera rejected the API token' : 'Connect to your BodyCam',
                    style: context.text.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: DaSpace.md),
            if (unauthorized)
              const Text('Scan this camera\'s QR sticker again in Camera settings to restore access.')
            else ...[
              const CamStep(1, 'Power the camera from the USB-C power bank.'),
              CamStep(
                2,
                'Tap "Join camera Wi-Fi"${ssid.isEmpty ? '' : ' ($ssid)'} and approve the system prompt. '
                'If asked, stay connected without internet.',
              ),
              const CamStep(3, 'Set up on your hotspot? Turn the hotspot on and tap Retry.'),
            ],
            const SizedBox(height: DaSpace.lg),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (ssid.isNotEmpty && !unauthorized)
                  FilledButton.icon(
                    icon: const Icon(Icons.wifi),
                    onPressed: () => device.useCameraWifi(),
                    label: const Text('Join camera Wi-Fi'),
                  ),
                if (unauthorized) FilledButton(onPressed: onSettings, child: const Text('Open settings')),
                OutlinedButton.icon(onPressed: device.refresh, icon: const Icon(Icons.refresh), label: const Text('Retry')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusGrid extends StatelessWidget {
  final CameraStatus status;
  const _StatusGrid({required this.status});

  @override
  Widget build(BuildContext context) {
    final s = status;
    final muted = context.colors.onSurfaceVariant;
    final items = <(IconData, String, String, Color?)>[
      (
        Icons.sd_card_outlined,
        'Storage',
        s.sdMounted ? '${(s.sdFreeMB / 1024).toStringAsFixed(1)} GB free' : 'No MicroSD',
        !s.sdMounted || s.storageLow ? context.status.warn : null,
      ),
      (Icons.power_outlined, 'Power', 'Power bank', null),
      (Icons.high_quality_outlined, 'Video', '${s.framesize} · ${s.targetFps} fps', null),
      (Icons.speed_outlined, 'Measured', s.recording ? '${s.fps.toStringAsFixed(1)} fps' : '—', null),
      (Icons.insert_drive_file_outlined, 'File', s.currentFile.isEmpty ? '—' : s.currentFile, null),
      (Icons.schedule_outlined, 'Clock', s.timeSynced ? 'Synced from phone' : 'Not synced', s.timeSynced ? null : context.status.warn),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 520 ? 3 : 2;
        final w = (c.maxWidth - DaSpace.sm * (cols - 1)) / cols;
        return Wrap(
          spacing: DaSpace.sm,
          runSpacing: DaSpace.sm,
          children: [
            for (final (icon, label, value, tone) in items)
              SizedBox(
                width: w,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(DaSpace.md),
                    child: Row(
                      children: [
                        Icon(icon, size: 20, color: tone ?? muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label, style: TextStyle(fontSize: 11, color: muted)),
                              const SizedBox(height: 2),
                              Text(
                                value,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w600, color: tone, fontFeatures: DaFonts.tabular),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
