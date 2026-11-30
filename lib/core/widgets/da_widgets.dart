import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../device/device_link.dart';
import 'motion.dart';

export 'content_width.dart';
export 'motion.dart';
export 'skeleton.dart';

/// Section label in small caps above a group of content, with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.padding});
  final String title;
  final Widget? action;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding ?? const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.xl, DaSpace.sm, DaSpace.sm),
    child: SizedBox(
      height: 32,
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(title.toUpperCase(), style: context.text.labelSmall)),
          ),
          ?action,
        ],
      ),
    ),
  );
}

/// Rounded surface card with consistent padding; tappable when [onTap] is set.
class DaCard extends StatelessWidget {
  const DaCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(DaSpace.lg),
    this.highlight = false,
    this.accent,
    this.semanticLabel,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Tinted with the primary colour to draw attention (first-run, recommendations).
  final bool highlight;

  /// Optional tint (e.g. a module's accent colour) for a subtle top-left wash.
  final Color? accent;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = highlight ? c.primary : accent;
    final radius = BorderRadius.circular(DaRadius.lg);
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: c.surfaceContainerLow,
          gradient: tint == null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(tint.withValues(alpha: context.isDark ? 0.16 : 0.10), c.surfaceContainerLow),
                    c.surfaceContainerLow,
                  ],
                ),
          border: Border.all(color: tint != null ? tint.withValues(alpha: 0.35) : context.surfaces.hairline),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onTap!();
                  },
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Product/module glyph in a tinted rounded square. Prefer `ModuleIcon` for modules.
class ModuleGlyph extends StatelessWidget {
  const ModuleGlyph(this.icon, {super.key, this.size = 44, this.color});
  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? context.colors.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent.withValues(alpha: 0.28), accent.withValues(alpha: 0.10)],
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: accent.withValues(alpha: 0.30)),
      ),
      child: Icon(icon, color: context.isDark ? Color.lerp(accent, Colors.white, 0.25) : accent, size: size * 0.5),
    );
  }
}

enum PillTone { ok, warn, error, info, muted, accent }

/// Small status label with a dot. Animates between states.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.tone = PillTone.muted, this.pulse = false, this.icon});

  factory StatusPill.link(LinkStatus s, {Key? key}) => StatusPill(
    s.label,
    key: key,
    tone: switch (s) {
      LinkStatus.connected => PillTone.ok,
      LinkStatus.connecting || LinkStatus.pairing || LinkStatus.reconnecting => PillTone.info,
      LinkStatus.failed || LinkStatus.unauthorized => PillTone.error,
      _ => PillTone.muted,
    },
    pulse: s == LinkStatus.connecting || s == LinkStatus.pairing || s == LinkStatus.reconnecting,
  );

  final String label;
  final PillTone tone;
  final bool pulse;
  final IconData? icon;

  static Color toneColor(BuildContext context, PillTone tone) => switch (tone) {
    PillTone.ok => context.status.ok,
    PillTone.warn => context.status.warn,
    PillTone.error => context.status.error,
    PillTone.info => context.status.info,
    PillTone.muted => context.status.muted,
    PillTone.accent => context.colors.primary,
  };

  @override
  Widget build(BuildContext context) {
    final color = toneColor(context, tone);
    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: AnimatedSwitcher(
        duration: DaMotion.reduced(context) ? Duration.zero : DaMotion.normal,
        child: Container(
          key: ValueKey('$label$tone'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: context.isDark ? 0.14 : 0.10),
            borderRadius: BorderRadius.circular(DaRadius.pill),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) Icon(icon, size: 13, color: color) else _Dot(color: color, pulse: pulse && !DaMotion.reduced(context)),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({required this.color, required this.pulse});
  final Color color;
  final bool pulse;
  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);

  @override
  void initState() {
    super.initState();
    if (widget.pulse) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_Dot old) {
    super.didUpdateWidget(old);
    if (widget.pulse && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.pulse && _c.isAnimating) {
      _c.stop();
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.3, end: 1.0).animate(_c),
    child: Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        color: widget.color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.5), blurRadius: 4)],
      ),
    ),
  );
}

/// Friendly empty state with an optional call to action.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action, this.secondaryAction});
  final IconData icon;
  final String title, message;
  final Widget? action;
  final Widget? secondaryAction;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(DaSpace.xxl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: FadeSlideIn(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RingedIcon(icon: icon),
              const SizedBox(height: DaSpace.xl),
              Text(title, style: context.text.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: DaSpace.sm),
              Text(
                message,
                style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[const SizedBox(height: DaSpace.xl), action!],
              if (secondaryAction != null) ...[const SizedBox(height: DaSpace.sm), secondaryAction!],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Icon centred in two hairline rings: the brand's orbit motif at small scale.
class _RingedIcon extends StatelessWidget {
  const _RingedIcon({required this.icon});
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final (d, a) in const [(112.0, 0.16), (84.0, 0.32)])
            Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: c.primary.withValues(alpha: a)),
              ),
            ),
          ModuleGlyph(icon, size: 60),
        ],
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.error_outline,
    title: 'Something went wrong',
    message: message,
    action: onRetry == null
        ? null
        : OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
  );
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label});
  final String? label;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5)),
        if (label != null) ...[
          const SizedBox(height: DaSpace.lg),
          Text(label!, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
        ],
      ],
    ),
  );
}

/// Label/value row for detail screens. Wraps under the label when space is tight.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.icon});
  final String label, value;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[Icon(icon, size: 18, color: context.colors.onSurfaceVariant), const SizedBox(width: DaSpace.md)],
        Expanded(
          flex: 4,
          child: Text(label, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
        ),
        const SizedBox(width: DaSpace.md),
        Expanded(
          flex: 6,
          child: Text(
            value,
            style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500, fontFeatures: DaFonts.tabular),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    ),
  );
}

/// Banner for app-wide conditions (offline, local mode, warnings).
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.icon, required this.text, this.tone = PillTone.info, this.action, this.title});
  final IconData icon;
  final String text;
  final String? title;
  final PillTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final color = StatusPill.toneColor(context, tone);
    return Container(
      padding: const EdgeInsets.fromLTRB(DaSpace.md, DaSpace.md, DaSpace.sm, DaSpace.md),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.08), context.colors.surfaceContainerLow),
        borderRadius: BorderRadius.circular(DaRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(DaRadius.sm)),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: DaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) Text(title!, style: context.text.titleSmall),
                Text(text, style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Grouped list container: rows separated by hairlines inside one rounded card.
class DaGroup extends StatelessWidget {
  const DaGroup({super.key, required this.children, this.padding = EdgeInsets.zero});
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(DaRadius.lg),
      border: Border.all(color: context.surfaces.hairline),
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: padding,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(indent: DaSpace.lg, endIndent: DaSpace.lg, color: context.surfaces.hairline),
              children[i],
            ],
          ],
        ),
      ),
    ),
  );
}

/// Large numeric statistic with a caption, using tabular figures.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, this.icon, this.tone});
  final String value, label;
  final IconData? icon;
  final PillTone? tone;

  @override
  Widget build(BuildContext context) {
    final color = tone == null ? context.colors.primary : StatusPill.toneColor(context, tone!);
    return Semantics(
      label: '$value $label',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 6)],
              Flexible(
                child: Text(label.toUpperCase(), style: context.text.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: context.text.headlineMedium?.copyWith(fontFeatures: DaFonts.tabular, height: 1.1)),
        ],
      ),
    );
  }
}

/// Human "5 min ago" style time.
String timeAgo(DateTime? t, {DateTime? now}) {
  if (t == null) return 'Never';
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inSeconds < 60) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} d ago';
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}
