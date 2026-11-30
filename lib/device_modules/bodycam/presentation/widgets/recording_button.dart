import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/tokens.dart';
import 'cam_kit.dart';

/// Large record control. Its state always mirrors the camera's reported state: tapping only sends
/// the command (busy spinner) and the ring changes after the camera confirms via /api/status.
class RecordingButton extends StatefulWidget {
  final bool recording;
  final bool enabled;
  final bool busy;
  final VoidCallback onPressed;

  const RecordingButton({super.key, required this.recording, required this.enabled, required this.busy, required this.onPressed});

  @override
  State<RecordingButton> createState() => _RecordingButtonState();
}

class _RecordingButtonState extends State<RecordingButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  void _sync() {
    final animate = widget.recording && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animate) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(RecordingButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final red = recRed(context);
    final active = widget.enabled && !widget.busy;
    final ring = widget.enabled ? (widget.recording ? red : context.colors.onSurface) : context.colors.outline;
    final label = widget.busy
        ? (widget.recording ? 'STOPPING…' : 'STARTING…')
        : widget.recording
        ? 'STOP RECORDING'
        : 'START RECORDING';
    return Semantics(
      button: true,
      enabled: active,
      label: widget.recording ? 'Stop recording' : 'Start recording',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 132,
            height: 132,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.recording)
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, _) => Container(
                      width: 104 + 28 * _pulse.value,
                      height: 104 + 28 * _pulse.value,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: red.withValues(alpha: 0.45 * (1 - _pulse.value)), width: 2),
                      ),
                    ),
                  ),
                Material(
                  type: MaterialType.circle,
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: active
                        ? () {
                            HapticFeedback.mediumImpact();
                            widget.onPressed();
                          }
                        : null,
                    child: AnimatedContainer(
                      duration: DaMotion.normal,
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: ring, width: 4),
                      ),
                      alignment: Alignment.center,
                      child: widget.busy
                          ? SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3, color: red))
                          : AnimatedContainer(
                              duration: DaMotion.normal,
                              curve: DaMotion.curve,
                              width: widget.recording ? 38 : 78,
                              height: widget.recording ? 38 : 78,
                              decoration: BoxDecoration(
                                color: widget.enabled ? red : context.colors.outline,
                                borderRadius: BorderRadius.circular(widget.recording ? 10 : 39),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: widget.enabled ? context.colors.onSurface : context.colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
