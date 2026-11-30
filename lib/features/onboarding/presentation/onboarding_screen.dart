import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../settings/app_preferences.dart';

class _Page {
  const _Page(this.icon, this.title, this.body);
  final IconData icon;
  final String title, body;
}

/// First-run introduction. Permissions are explained here but requested only by the module that
/// needs them, at the moment they are needed.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pc = PageController();
  int _i = 0;

  static const _pages = [
    _Page(
      Icons.hub_outlined,
      'One app for every DevoArc device',
      'OrbitDrive, BodyCam and future DevoArc products live side by side in one app.',
    ),
    _Page(
      Icons.extension_outlined,
      'Install only what you own',
      'Each product has a module. Install it from Explore, then pair your device. Modules are verified before they are activated.',
    ),
    _Page(
      Icons.bluetooth_searching,
      'Bluetooth, camera and location',
      'Bluetooth finds and pairs nearby devices. The camera scans pairing QR codes. OrbitDrive uses location for speed and weather. '
          'The app asks for each permission only when a module needs it.',
    ),
    _Page(
      Icons.lock_outline,
      'Your devices, secured',
      'Device credentials are kept in the phone\'s secure storage. Controls only report success when the device confirms it.',
    ),
  ];

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(onboardingDoneProvider.notifier).complete();
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final last = _i == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _finish, child: const Text('Skip')),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pc,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _i = i),
                itemBuilder: (_, i) {
                  final p = _pages[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: DaSpace.xxl),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _Emblem(icon: p.icon),
                        const SizedBox(height: DaSpace.xxl),
                        Text(p.title, style: context.text.headlineSmall, textAlign: TextAlign.center),
                        const SizedBox(height: DaSpace.md),
                        Text(
                          p.body,
                          style: context.text.bodyLarge?.copyWith(color: context.colors.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var k = 0; k < _pages.length; k++)
                  AnimatedContainer(
                    duration: DaMotion.normal,
                    curve: DaMotion.curve,
                    margin: const EdgeInsets.all(4),
                    width: k == _i ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: k == _i ? context.colors.primary : context.colors.outline,
                      borderRadius: BorderRadius.circular(DaRadius.pill),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(DaSpace.gutter),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: last ? _finish : () => _pc.nextPage(duration: DaMotion.normal, curve: DaMotion.curve),
                  child: Text(last ? 'Get started' : 'Next'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Orbit emblem: hairline rings with satellites slowly circling the page's icon. The brand
/// motif, no illustrations. Static when the OS asks to reduce motion.
class _Emblem extends StatefulWidget {
  const _Emblem({required this.icon});
  final IconData icon;
  @override
  State<_Emblem> createState() => _EmblemState();
}

class _EmblemState extends State<_Emblem> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 24));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DaMotion.reduced(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: SizedBox(
        width: 220,
        height: 220,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _spin,
              builder: (_, _) => CustomPaint(size: const Size.square(220), painter: _OrbitPainter(c.primary, _spin.value)),
            ),
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.primaryContainer, Color.alphaBlend(c.primary.withValues(alpha: 0.10), c.surfaceContainerLow)],
                ),
                border: Border.all(color: c.primary.withValues(alpha: 0.45)),
              ),
              child: AnimatedSwitcher(
                duration: DaMotion.normal,
                child: Icon(widget.icon, key: ValueKey(widget.icon), size: 40, color: c.onPrimaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.color, this.t);
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const rings = [(76.0, 0.45, 1.0, 0.0), (108.0, 0.22, -0.6, 2.1)];
    for (final (r, alpha, speed, phase) in rings) {
      ring.color = color.withValues(alpha: alpha);
      canvas.drawCircle(c, r, ring);
      final a = phase + t * 2 * math.pi * speed;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawCircle(p, 5, Paint()..color = color);
      canvas.drawCircle(p, 9, Paint()..color = color.withValues(alpha: 0.18));
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) => old.t != t || old.color != color;
}
