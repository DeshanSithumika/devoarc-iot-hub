import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/tokens.dart';

import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';

/// Module-scoped presentation defaults: card gutters (the hub card theme has no margin), and a
/// readable maximum content width on tablets. Wrap every OrbitDrive screen body in this.
class OrbitScope extends StatelessWidget {
  const OrbitScope({super.key, required this.child});
  final Widget child;
  static const maxWidth = 720.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Theme(
      data: t.copyWith(
        cardTheme: t.cardTheme.copyWith(margin: const EdgeInsets.symmetric(horizontal: DaSpace.gutter, vertical: 6)),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}

/// Small status pill: coloured dot (optionally pulsing) or icon + label.
class StatusPill extends StatefulWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool pulse;
  const StatusPill(this.label, this.color, {super.key, this.icon, this.pulse = false});
  @override
  State<StatusPill> createState() => _StatusPillState();
}

class _StatusPillState extends State<StatusPill> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  void _sync() {
    final animate = widget.pulse && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animate && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!animate) {
      _c.value = 1;
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StatusPill old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    return Semantics(
      label: 'Status: ${widget.label}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(DaRadius.pill)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.icon != null)
              Icon(widget.icon, size: 14, color: color)
            else
              FadeTransition(
                opacity: widget.pulse ? Tween(begin: 0.3, end: 1.0).animate(_c) : const AlwaysStoppedAnimation(1),
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              ),
            const SizedBox(width: 6),
            Text(
              widget.label,
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Round quick-action button with a caption (used in rows of 4). Gives haptic feedback.
class QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const QuickAction(this.icon, this.label, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Expanded(
      child: Semantics(
        button: true,
        enabled: on,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(DaRadius.md),
          onTap: on
              ? () {
                  HapticFeedback.selectionClick();
                  onTap!();
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: DaSpace.sm),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: DaMotion.fast,
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: on ? context.oc.accentSoft : context.oc.bg3,
                    borderRadius: BorderRadius.circular(DaRadius.md),
                    border: Border.all(color: on ? context.oc.accent.withValues(alpha: 0.35) : Colors.transparent),
                  ),
                  child: Icon(icon, color: on ? context.oc.accent : context.oc.text2.withValues(alpha: 0.5)),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: DaFonts.tabular,
                    color: on ? context.oc.text : context.oc.text2.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small uppercase section label above a group of cards.
class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(DaSpace.gutter + 4, DaSpace.xl, DaSpace.gutter, DaSpace.xs),
    child: Semantics(header: true, child: Text(text.toUpperCase(), style: Theme.of(context).textTheme.labelSmall)),
  );
}

/// Large numeric readout: Space Grotesk, tabular figures, unit baseline-aligned.
class Readout extends StatelessWidget {
  const Readout(this.value, {super.key, this.unit, this.size = 88, this.color});
  final String value;
  final String? unit;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(
        value,
        style: TextStyle(
          fontFamily: DaFonts.display,
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w700,
          letterSpacing: -size * 0.03,
          fontFeatures: DaFonts.tabular,
          color: color ?? context.oc.text,
        ),
      ),
      if (unit != null) ...[
        const SizedBox(width: 6),
        Text(
          unit!,
          style: TextStyle(fontFamily: DaFonts.display, fontSize: size * 0.22, fontWeight: FontWeight.w600, color: context.oc.text2),
        ),
      ],
    ],
  );
}

/// Freshness of a live value shown on a card.
enum Freshness { live, stale, waiting, off }

class FreshnessBadge extends StatelessWidget {
  const FreshnessBadge(this.state, {super.key, this.liveLabel = 'Live'});
  final Freshness state;
  final String liveLabel;
  @override
  Widget build(BuildContext context) => switch (state) {
    Freshness.live => StatusPill(liveLabel, context.oc.ok, pulse: true),
    Freshness.stale => StatusPill('Stale', context.oc.warn),
    Freshness.waiting => StatusPill('Waiting', context.oc.text2, pulse: true),
    Freshness.off => StatusPill('Off', context.oc.text2),
  };
}

/// Four signal bars from an RSSI in dBm (BLE thresholds).
class SignalBars extends StatelessWidget {
  const SignalBars(this.rssi, {super.key, this.size = 18});
  final int? rssi;
  final double size;

  static int bars(int? rssi) => rssi == null
      ? 0
      : rssi > -60
      ? 4
      : rssi > -72
      ? 3
      : rssi > -85
      ? 2
      : 1;

  static String quality(int? rssi) => switch (bars(rssi)) {
    4 => 'Excellent',
    3 => 'Good',
    2 => 'Fair',
    1 => 'Weak',
    _ => 'No signal',
  };

  @override
  Widget build(BuildContext context) {
    final n = bars(rssi);
    final on = n >= 3 ? context.oc.ok : (n == 2 ? context.oc.warn : context.oc.err);
    return Semantics(
      label: 'Signal ${quality(rssi)}',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 1; i <= 4; i++)
              Container(
                width: size / 6,
                height: size * (0.25 + 0.25 * (i - 1)),
                decoration: BoxDecoration(color: i <= n ? on : context.oc.line, borderRadius: BorderRadius.circular(1.5)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Numbered progress for multi-step flows (pairing).
class StepIndicator extends StatelessWidget {
  const StepIndicator({super.key, required this.steps, required this.current});
  final List<String> steps;
  final int current;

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
                      color: i <= current ? context.oc.accent : context.oc.line,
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
                      color: i == current ? context.oc.text : context.oc.text2,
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

/// Expanding rings behind an icon: "searching / waiting for the device".
class PulseRings extends StatefulWidget {
  const PulseRings({super.key, required this.icon, this.size = 160, this.active = true});
  final IconData icon;
  final double size;
  final bool active;
  @override
  State<PulseRings> createState() => _PulseRingsState();
}

class _PulseRingsState extends State<PulseRings> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.active && !reduce) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void didUpdateWidget(PulseRings old) {
    super.didUpdateWidget(old);
    if (!widget.active) _c.stop();
    if (widget.active && !_c.isAnimating && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.oc.accent;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            for (var k = 0; k < 3; k++)
              Builder(
                builder: (_) {
                  final t = widget.active ? (_c.value + k / 3) % 1 : 0.5 + k * 0.15;
                  final d = widget.size * (0.42 + 0.58 * t);
                  return Container(
                    width: d,
                    height: d,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: a.withValues(alpha: (1 - t) * 0.5), width: 1.4),
                    ),
                  );
                },
              ),
            Container(
              width: widget.size * 0.42,
              height: widget.size * 0.42,
              decoration: BoxDecoration(shape: BoxShape.circle, color: context.oc.accentSoft),
              child: Icon(widget.icon, color: a, size: widget.size * 0.2),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centered message for empty/error states with an optional action.
class OrbitMessage extends StatelessWidget {
  const OrbitMessage({super.key, required this.icon, required this.title, required this.body, this.color, this.actions = const []});
  final IconData icon;
  final String title, body;
  final Color? color;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(DaSpace.xl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: (color ?? context.oc.accent).withValues(alpha: 0.14), shape: BoxShape.circle),
          child: Icon(icon, color: color ?? context.oc.accent, size: 30),
        ),
        const SizedBox(height: DaSpace.lg),
        Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: DaSpace.sm),
        Text(
          body,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.oc.text2, height: 1.4),
        ),
        if (actions.isNotEmpty) ...[const SizedBox(height: DaSpace.xl), ...actions],
      ],
    ),
  );
}

/// Asks for a short text message to show on the OrbitDrive. Returns null when cancelled.
Future<String?> askMessage(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Message to OrbitDrive'),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 80,
        maxLines: 3,
        minLines: 1,
        decoration: const InputDecoration(hintText: 'e.g. Back in 10 minutes'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim().isEmpty ? null : c.text.trim()), child: const Text('Show')),
      ],
    ),
  );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Battery icon matching a percentage.
IconData batteryIcon(int? pct, {bool charging = false}) {
  if (charging) return Icons.battery_charging_full;
  if (pct == null) return Icons.battery_unknown;
  if (pct > 90) return Icons.battery_full;
  if (pct > 70) return Icons.battery_6_bar;
  if (pct > 50) return Icons.battery_5_bar;
  if (pct > 35) return Icons.battery_4_bar;
  if (pct > 20) return Icons.battery_3_bar;
  if (pct > 10) return Icons.battery_2_bar;
  return Icons.battery_alert;
}

IconData wifiIcon(int? rssi) {
  if (rssi == null) return Icons.wifi_off;
  if (rssi > -60) return Icons.wifi;
  if (rssi > -72) return Icons.wifi_2_bar;
  return Icons.wifi_1_bar;
}
