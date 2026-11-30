import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/tokens.dart';

/// BodyCam's brand accent (recording / camera identity). Teal from the hub theme stays the
/// primary interaction colour; amber marks camera-specific state.
const camAmber = Color(0xFFF2A33A);

/// Recording red, consistent across light and dark.
Color recRed(BuildContext context) => context.status.error;

/// Module-scoped layout defaults: card gutters (hub cards have no margin) and a readable max width.
class CamScope extends StatelessWidget {
  const CamScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Theme(
      data: t.copyWith(cardTheme: t.cardTheme.copyWith(margin: EdgeInsets.zero)),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child),
      ),
    );
  }
}

/// Status pill with an optional pulsing dot (transitional or live states).
class CamPill extends StatefulWidget {
  const CamPill(this.label, this.color, {super.key, this.pulse = false, this.icon});
  final String label;
  final Color color;
  final bool pulse;
  final IconData? icon;
  @override
  State<CamPill> createState() => _CamPillState();
}

class _CamPillState extends State<CamPill> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  void _sync() {
    final animate = widget.pulse && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animate) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
      _c.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(CamPill old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Status: ${widget.label}',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(DaRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.icon != null)
            Icon(widget.icon, size: 14, color: widget.color)
          else
            FadeTransition(
              opacity: widget.pulse ? Tween(begin: 0.3, end: 1.0).animate(_c) : const AlwaysStoppedAnimation(1),
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
              ),
            ),
          const SizedBox(width: 6),
          Text(
            widget.label,
            style: TextStyle(color: widget.color, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

/// Numbered progress for the pairing flow.
class CamSteps extends StatelessWidget implements PreferredSizeWidget {
  const CamSteps({super.key, required this.steps, required this.current});
  final List<String> steps;
  final int current;

  @override
  Size get preferredSize => const Size.fromHeight(46);

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step ${current + 1} of ${steps.length}: ${steps[current]}',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.sm, DaSpace.gutter, DaSpace.md),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: DaMotion.normal,
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= current ? context.colors.primary : context.colors.outlineVariant,
                      borderRadius: BorderRadius.circular(DaRadius.pill),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    steps[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: i == current ? FontWeight.w700 : FontWeight.w500,
                      color: i == current ? context.colors.onSurface : context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (i < steps.length - 1) const SizedBox(width: DaSpace.sm),
          ],
        ],
      ),
    ),
  );
}

/// Centered empty / error / progress message with optional actions.
class CamMessage extends StatelessWidget {
  const CamMessage({super.key, required this.icon, required this.title, this.body, this.color, this.actions = const [], this.busy = false});
  final IconData icon;
  final String title;
  final String? body;
  final Color? color;
  final List<Widget> actions;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.primary;
    return Padding(
      padding: const EdgeInsets.all(DaSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (busy) SizedBox.expand(child: CircularProgressIndicator(strokeWidth: 2.5, color: c)),
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(color: c.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: Icon(icon, color: c, size: 28),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: DaSpace.lg),
          Text(title, textAlign: TextAlign.center, style: context.text.titleLarge),
          if (body != null) ...[
            const SizedBox(height: DaSpace.sm),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.onSurfaceVariant, height: 1.4),
            ),
          ],
          if (actions.isNotEmpty) ...[const SizedBox(height: DaSpace.xl), ...actions],
        ],
      ),
    );
  }
}

/// Placeholder bar shown while content loads.
class CamSkeleton extends StatelessWidget {
  const CamSkeleton({super.key, this.height = 64});
  final double height;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(color: context.colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(DaRadius.md)),
  );
}

/// Numbered instruction row.
class CamStep extends StatelessWidget {
  const CamStep(this.n, this.text, {super.key});
  final int n;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: context.colors.primaryContainer, shape: BoxShape.circle),
          child: Text(
            '$n',
            style: TextStyle(color: context.colors.onPrimaryContainer, fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
        const SizedBox(width: DaSpace.md),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(text, style: const TextStyle(height: 1.35)),
          ),
        ),
      ],
    ),
  );
}

String camClock(int s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}
