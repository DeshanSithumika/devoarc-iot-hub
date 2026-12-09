import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';

/// Self-centring 2-axis stick. Reports x (right +) and y (up +), each -1..1, while dragged and 0,0
/// when released.
class Joystick extends StatefulWidget {
  const Joystick({super.key, required this.onChanged, this.size = 200, this.enabled = true, this.label});
  final void Function(double x, double y) onChanged;
  final double size;
  final bool enabled;
  final String? label;

  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  Offset _knob = Offset.zero; // -1..1 in both axes, y down

  double get _radius => widget.size / 2;

  void _update(Offset local) {
    final c = Offset(_radius, _radius);
    var v = (local - c) / (_radius * 0.78);
    if (v.distance > 1) v = v / v.distance;
    setState(() => _knob = v);
    widget.onChanged(v.dx, -v.dy);
  }

  void _release() {
    setState(() => _knob = Offset.zero);
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final knob = widget.size * 0.34;
    final travel = _radius * 0.78;
    return Semantics(
      label: widget.label ?? 'Joystick',
      child: GestureDetector(
        onPanStart: widget.enabled
            ? (d) {
                HapticFeedback.selectionClick();
                _update(d.localPosition);
              }
            : null,
        onPanUpdate: widget.enabled ? (d) => _update(d.localPosition) : null,
        onPanEnd: widget.enabled ? (_) => _release() : null,
        onPanCancel: widget.enabled ? _release : null,
        child: SizedBox.square(
          dimension: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.surfaceContainerHighest.withValues(alpha: widget.enabled ? 0.6 : 0.3),
                  border: Border.all(color: cs.outlineVariant),
                ),
              ),
              CustomPaint(size: Size.square(widget.size), painter: _CrossPainter(cs.outlineVariant)),
              Transform.translate(
                offset: Offset(_knob.dx * travel, _knob.dy * travel),
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.enabled ? cs.primary : cs.onSurface.withValues(alpha: 0.25),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 3))],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  _CrossPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    final r = size.width / 2;
    final inset = r * 0.25;
    canvas
      ..drawLine(Offset(r, inset), Offset(r, size.height - inset), p)
      ..drawLine(Offset(inset, r), Offset(size.width - inset, r), p)
      ..drawCircle(Offset(r, r), r * 0.78, p..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(_CrossPainter old) => old.color != color;
}
