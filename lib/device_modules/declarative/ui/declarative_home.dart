import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../features/devices/data/device_repository.dart';
import '../../../features/devices/domain/registered_device.dart';
import '../../../features/modules/domain/module_manifest.dart';
import '../declarative_providers.dart';
import '../runtime/declarative_link.dart';
import '../spec/expr.dart';
import '../spec/runtime_spec.dart';
import 'joystick.dart';
import 'module_icons.dart';

/// Device screen of a declarative module, built from its `runtime.screen` description. The link
/// lives while this screen is open and the app is in the foreground; leaving stops the frames and
/// the device's own failsafe takes over.
class DeclarativeHomeScreen extends ConsumerStatefulWidget {
  const DeclarativeHomeScreen({super.key, required this.device, required this.manifest, required this.spec});
  final RegisteredDevice device;
  final ModuleManifest manifest;
  final RuntimeSpec spec;

  @override
  ConsumerState<DeclarativeHomeScreen> createState() => _DeclarativeHomeScreenState();
}

class _DeclarativeHomeScreenState extends ConsumerState<DeclarativeHomeScreen> with WidgetsBindingObserver {
  late final DeclarativeLink _link;

  @override
  void initState() {
    super.initState();
    _link = DeclarativeLink(
      spec: widget.spec,
      transport: ref.read(declarativeTransportProvider),
      bleId: widget.device.hardwareId,
      deviceId: widget.device.id,
    )..addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final perms = ref.read(blePermissionsProvider);
    if (!await perms.granted() && !await perms.request()) return;
    await _link.connect();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _link.disconnect();
    } else if (state == AppLifecycleState.resumed) {
      _link.connect();
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _link
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(deviceProvider(widget.device.id)).value?.name ?? widget.device.name;
    final s = _link.status;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: ModalRoute.of(context)?.canPop ?? false ? 0 : DaSpace.gutter,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
            Text(widget.manifest.name, style: context.text.labelSmall?.copyWith(letterSpacing: 0.4)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.sm, DaSpace.gutter, DaSpace.xxl),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusPill(
              s.label,
              tone: switch (s) {
                LinkStatus.connected => PillTone.ok,
                LinkStatus.connecting || LinkStatus.reconnecting => PillTone.warn,
                LinkStatus.failed => PillTone.error,
                _ => PillTone.muted,
              },
              pulse: s == LinkStatus.connecting || s == LinkStatus.reconnecting,
              icon: Icons.bluetooth,
            ),
          ),
          if (!_link.isConnected && _link.error != null) ...[
            const SizedBox(height: DaSpace.md),
            InfoBanner(
              icon: Icons.bluetooth_searching,
              tone: PillTone.warn,
              text: '${_link.error}. Keep the device switched on and close to the phone; the app keeps trying.',
            ),
          ],
          for (final w in widget.spec.screen) ..._top(w),
        ],
      ),
    );
  }

  Iterable<Widget> _top(WidgetSpec w) sync* {
    if (!_visible(w)) return;
    yield SizedBox(height: w.type == 'status' ? DaSpace.md : DaSpace.lg);
    yield _build(w);
  }

  // ------------------------------------------------------------------ evaluation helpers

  bool _visible(WidgetSpec w) => _link.test(w['visible']);
  String _text(WidgetSpec w, String key) => w[key] == null ? '' : show(_link.eval(w[key]!));
  bool _enabled(WidgetSpec w) => _link.isConnected && _link.test(w['enabled']);

  PillTone? _tone(WidgetSpec w) {
    final e = w['tone'];
    if (e == null) return null;
    final v = show(_link.eval(e));
    return PillTone.values.where((t) => t.name == v).firstOrNull;
  }

  num _num(String name) {
    final v = _link.lookup(name);
    return v is num ? v : 0;
  }

  List<Widget> _kids(List<WidgetSpec> ws) => [
    for (final w in ws)
      if (_visible(w)) _build(w),
  ];

  // ------------------------------------------------------------------ widgets

  Widget _build(WidgetSpec w) {
    switch (w.type) {
      case 'row':
        final kids = _kids(w.children);
        if (w.props['expand'] == false) {
          return Row(mainAxisAlignment: MainAxisAlignment.spaceAround, crossAxisAlignment: CrossAxisAlignment.start, children: kids);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, k) in kids.indexed) ...[if (i > 0) const SizedBox(width: DaSpace.sm), Expanded(child: k)],
          ],
        );
      case 'column':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, k) in _kids(w.children).indexed) ...[if (i > 0) const SizedBox(height: DaSpace.md), k],
          ],
        );
      case 'card':
        return DaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, k) in _kids(w.children).indexed) ...[if (i > 0) const SizedBox(height: DaSpace.md), k],
            ],
          ),
        );
      case 'status':
        return Wrap(spacing: DaSpace.sm, runSpacing: DaSpace.sm, children: _kids(w.items));
      case 'pill':
        return StatusPill(
          _text(w, 'text'),
          tone: _tone(w) ?? PillTone.muted,
          icon: w.props['icon'] == null ? null : moduleIcon(w.props['icon']),
        );
      case 'banner':
        return InfoBanner(
          icon: moduleIcon(w.props['icon'], fallback: Icons.info_outline),
          tone: _tone(w) ?? PillTone.info,
          text: _text(w, 'text'),
        );
      case 'text':
        final style = switch (w.props['style']) {
          'title' => context.text.titleMedium,
          'small' => context.text.bodySmall,
          'label' => context.text.labelSmall,
          _ => context.text.bodyMedium,
        };
        return Text(_text(w, 'text'), style: style);
      case 'stat':
        return StatTile(
          value: _text(w, 'value'),
          label: _text(w, 'label'),
          icon: w.props['icon'] == null ? null : moduleIcon(w.props['icon']),
          tone: _tone(w),
        );
      case 'slider':
        return _slider(w);
      case 'joystick':
        return _joystick(w);
      case 'toggle':
        final bind = w.binds['bind']!;
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_text(w, 'label')),
          value: truthy(_link.lookup(bind)),
          onChanged: _enabled(w) ? (v) => _link.set({bind: v}) : null,
        );
      case 'button':
        return _button(w);
      case 'spacer':
        return SizedBox(height: (w.props['size'] as num? ?? DaSpace.lg).toDouble());
    }
    return const SizedBox.shrink();
  }

  Widget _slider(WidgetSpec w) {
    final bind = w.binds['bind']!;
    final v = widget.spec.state[bind]!;
    final min = (v.min ?? 0).toDouble(), max = (v.max ?? 1).toDouble();
    final value = _num(bind).toDouble().clamp(min, max);
    final label = _text(w, 'label');
    final slider = Slider(
      value: value,
      min: min,
      max: max,
      onChanged: _enabled(w) ? (x) => _link.set({bind: x}) : null,
      semanticFormatterCallback: (x) => '$label ${w['display'] == null ? x.toStringAsFixed(2) : _text(w, 'display')}',
    );
    final display = w['display'] == null
        ? null
        : Text(_text(w, 'display'), style: context.text.titleMedium?.copyWith(fontFeatures: DaFonts.tabular));
    if (w.props['vertical'] == true) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label.isNotEmpty) Text(label, style: context.text.labelSmall),
          SizedBox(height: 200, child: RotatedBox(quarterTurns: 3, child: slider)),
          ?display,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: context.text.labelSmall)),
            ?display,
          ],
        ),
        slider,
      ],
    );
  }

  Widget _joystick(WidgetSpec w) {
    final x = w.binds['x']!, y = w.binds['y']!;
    final x0 = widget.spec.state[x]!.initial, y0 = widget.spec.state[y]!.initial;
    final label = _text(w, 'label');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label.isNotEmpty) ...[Text(label, style: context.text.labelSmall), const SizedBox(height: DaSpace.sm)],
        Joystick(
          size: (w.props['size'] as num? ?? 190).toDouble(),
          enabled: _enabled(w),
          label: label.isEmpty ? 'Joystick' : label,
          onChanged: (dx, dy) => _link.set(dx == 0 && dy == 0 ? {x: x0, y: y0} : {x: dx, y: dy}),
        ),
      ],
    );
  }

  Widget _button(WidgetSpec w) {
    final enabled = _enabled(w);
    final label = Text(_text(w, 'label'), overflow: TextOverflow.ellipsis);
    final iconName = w['icon'] == null ? null : show(_link.eval(w['icon']!));
    final icon = iconName == null || iconName.isEmpty ? null : Icon(moduleIcon(iconName));
    final highlight = _link.test(w['highlight'], orElse: false);
    void press() {
      switch (w.props['haptic']) {
        case 'light':
          HapticFeedback.lightImpact();
        case 'medium':
          HapticFeedback.mediumImpact();
        case 'heavy':
          HapticFeedback.heavyImpact();
      }
      _link.run(w.actions);
    }

    const size = Size.fromHeight(52);
    final onPressed = enabled ? press : null;
    switch (w.props['style']) {
      case 'outlined':
        return icon == null
            ? OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: size),
                onPressed: onPressed,
                child: label,
              )
            : OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: size),
                onPressed: onPressed,
                icon: icon,
                label: label,
              );
      default:
        final bg = w.props['style'] == 'danger' ? context.status.error : (highlight ? context.status.ok : null);
        final style = FilledButton.styleFrom(minimumSize: size, backgroundColor: bg);
        return icon == null
            ? FilledButton(style: style, onPressed: onPressed, child: label)
            : FilledButton.icon(style: style, onPressed: onPressed, icon: icon, label: label);
    }
  }
}
