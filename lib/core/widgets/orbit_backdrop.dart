import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';

/// The brand's orbit motif: concentric hairline rings with a few satellite nodes, anchored at
/// [center] (fractional). Purely decorative; drawn behind hero headers.
class OrbitRingsPainter extends CustomPainter {
  OrbitRingsPainter({required this.color, this.center = const Offset(0.9, 0.1), this.progress = 1});

  final Color color;
  final Offset center;

  /// 0..1 reveal of the satellites (for a gentle entrance animation).
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * center.dx, size.height * center.dy);
    final base = size.shortestSide;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const radii = [0.38, 0.62, 0.9, 1.22];
    for (var i = 0; i < radii.length; i++) {
      ring.color = color.withValues(alpha: 0.22 - i * 0.04);
      canvas.drawCircle(c, base * radii[i], ring);
    }
    final dot = Paint()..color = color.withValues(alpha: 0.75 * progress);
    const sats = [(0.62, 200.0), (0.9, 235.0), (0.38, 160.0)];
    for (final (r, deg) in sats) {
      final a = (deg - 30 * (1 - progress)) * math.pi / 180;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * base * r, 3.2, dot);
    }
  }

  @override
  bool shouldRepaint(OrbitRingsPainter old) => old.color != color || old.center != center || old.progress != progress;
}

/// Hero surface: gradient + orbit rings + optional accent wash. Children are laid on top.
class OrbitBackdrop extends StatefulWidget {
  const OrbitBackdrop({super.key, required this.child, this.accent, this.center = const Offset(0.92, 0.05), this.borderRadius});
  final Widget child;
  final Color? accent;
  final Offset center;
  final BorderRadius? borderRadius;

  @override
  State<OrbitBackdrop> createState() => _OrbitBackdropState();
}

class _OrbitBackdropState extends State<OrbitBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.surfaces;
    final accent = widget.accent ?? context.colors.primary;
    return ClipRRect(
      borderRadius: widget.borderRadius ?? BorderRadius.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(accent.withValues(alpha: context.isDark ? 0.10 : 0.12), s.heroTop),
              s.heroBottom,
            ],
          ),
        ),
        child: CustomPaint(painter: _AnimatedRings(_c, accent, widget.center), child: widget.child),
      ),
    );
  }
}

class _AnimatedRings extends CustomPainter {
  _AnimatedRings(this.anim, this.color, this.center) : super(repaint: anim);
  final Animation<double> anim;
  final Color color;
  final Offset center;

  @override
  void paint(Canvas canvas, Size size) =>
      OrbitRingsPainter(color: color, center: center, progress: Curves.easeOutCubic.transform(anim.value)).paint(canvas, size);

  @override
  bool shouldRepaint(_AnimatedRings old) => old.color != color || old.center != center;
}
