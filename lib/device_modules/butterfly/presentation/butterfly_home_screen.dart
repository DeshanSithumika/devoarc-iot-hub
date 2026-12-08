import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/device/device_link.dart';
import '../../../core/widgets/da_widgets.dart';
import '../../../features/devices/data/device_repository.dart';
import '../../../features/devices/domain/registered_device.dart';
import '../butterfly_providers.dart';
import '../data/butterfly_link.dart';
import '../data/butterfly_protocol.dart';
import 'widgets/joystick.dart';

/// Flight controls for one registered butterfly. The Bluetooth link lives only while this screen is
/// open and the app is in the foreground; leaving it stops the frames, so the butterfly glides and
/// then switches its wings off.
class ButterflyHomeScreen extends ConsumerStatefulWidget {
  const ButterflyHomeScreen({super.key, required this.device});
  final RegisteredDevice device;

  @override
  ConsumerState<ButterflyHomeScreen> createState() => _ButterflyHomeScreenState();
}

class _ButterflyHomeScreenState extends ConsumerState<ButterflyHomeScreen> with WidgetsBindingObserver {
  late final ButterflyLink _link;

  @override
  void initState() {
    super.initState();
    _link = ButterflyLink(transport: ref.read(butterflyTransportProvider), bleId: widget.device.hardwareId, deviceId: widget.device.id)
      ..addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final perms = ref.read(butterflyPermissionsProvider);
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

  ButterflyControl get _c => _link.control;
  set _c(ButterflyControl v) => _link.control = v;

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(deviceProvider(widget.device.id)).value?.name ?? widget.device.name;
    final t = _link.telemetry;
    final connected = _link.isConnected;
    final remote = t?.remoteInControl ?? false;
    final canFly = connected && !remote;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: ModalRoute.of(context)?.canPop ?? false ? 0 : DaSpace.gutter,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
            Text('Bionic Butterfly', style: context.text.labelSmall?.copyWith(letterSpacing: 0.4)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.sm, DaSpace.gutter, DaSpace.xxl),
        children: [
          Wrap(
            spacing: DaSpace.sm,
            runSpacing: DaSpace.sm,
            children: [
              StatusPill(
                _link.status.label,
                tone: switch (_link.status) {
                  LinkStatus.connected => PillTone.ok,
                  LinkStatus.connecting || LinkStatus.reconnecting => PillTone.warn,
                  LinkStatus.failed => PillTone.error,
                  _ => PillTone.muted,
                },
                pulse: _link.status == LinkStatus.connecting || _link.status == LinkStatus.reconnecting,
                icon: Icons.bluetooth,
              ),
              if (t != null) StatusPill(t.state.label, tone: _stateTone(t.state)),
              if (t != null && t.source != ControlSource.none)
                StatusPill(remote ? 'Remote in control' : 'Phone in control', tone: remote ? PillTone.info : PillTone.accent),
            ],
          ),
          const SizedBox(height: DaSpace.lg),
          if (!connected && _link.error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: DaSpace.md),
              child: InfoBanner(
                icon: Icons.bluetooth_searching,
                tone: PillTone.warn,
                text: '${_link.error}. Keep the butterfly switched on and close to the phone; the app keeps trying.',
              ),
            ),
          if (remote)
            const Padding(
              padding: EdgeInsets.only(bottom: DaSpace.md),
              child: InfoBanner(
                icon: Icons.settings_remote,
                tone: PillTone.info,
                text: 'The radio remote has priority. Switch it off to fly with the phone.',
              ),
            ),
          if (t != null && t.state == FlightState.lowBattery)
            const Padding(
              padding: EdgeInsets.only(bottom: DaSpace.md),
              child: InfoBanner(icon: Icons.battery_alert, tone: PillTone.error, text: 'Battery low: the butterfly is gliding down. Land and charge it.'),
            ),
          _controls(context, canFly),
          const SizedBox(height: DaSpace.lg),
          _buttons(context, canFly),
          const SizedBox(height: DaSpace.xl),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  value: t == null || !t.hasBattery ? '–' : '${t.batteryVolts.toStringAsFixed(2)} V',
                  label: t?.batteryPct == null ? 'Battery' : 'Battery ${t!.batteryPct}%',
                  icon: Icons.battery_std,
                ),
              ),
              const SizedBox(width: DaSpace.md),
              Expanded(
                child: StatTile(
                  value: t == null ? '–' : (t.radioOk ? (t.remoteLinked ? 'Linked' : 'Ready') : 'Missing'),
                  label: 'Radio remote',
                  icon: Icons.settings_remote,
                  tone: t != null && !t.radioOk ? PillTone.warn : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: DaSpace.lg),
          Text(
            'Arm only with the throttle at zero. If the phone loses the butterfly it glides, then switches its wings off '
            'after 2.5 seconds.',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context, bool enabled) {
    final pct = (_c.throttle * 100).round();
    return DaCard(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Column(
            children: [
              Text('THROTTLE', style: context.text.labelSmall),
              SizedBox(
                height: 200,
                child: RotatedBox(
                  quarterTurns: 3,
                  child: Slider(
                    value: _c.throttle,
                    onChanged: enabled ? (v) => _c = _c.copyWith(throttle: v) : null,
                    semanticFormatterCallback: (v) => 'Throttle ${(v * 100).round()} percent',
                  ),
                ),
              ),
              Text('$pct%', style: context.text.titleMedium?.copyWith(fontFeatures: DaFonts.tabular)),
            ],
          ),
          Column(
            children: [
              Text('STEER · PITCH', style: context.text.labelSmall),
              const SizedBox(height: DaSpace.sm),
              Joystick(
                size: 190,
                enabled: enabled,
                label: 'Steer and pitch',
                onChanged: (x, y) => _c = _c.copyWith(steer: x, pitch: y),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buttons(BuildContext context, bool enabled) {
    final canArm = enabled && (_c.armed || _c.throttleByte == 0);
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: _c.armed ? context.status.ok : null,
            ),
            onPressed: canArm
                ? () {
                    HapticFeedback.mediumImpact();
                    _c = _c.copyWith(armed: !_c.armed, glide: false);
                  }
                : null,
            icon: Icon(_c.armed ? Icons.lock_open : Icons.lock),
            label: Text(_c.armed ? 'Armed' : (enabled && !canArm ? 'Throttle to 0' : 'Arm')),
          ),
        ),
        const SizedBox(width: DaSpace.sm),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: enabled && _c.armed ? () => _c = _c.copyWith(glide: !_c.glide) : null,
            icon: Icon(_c.glide ? Icons.flight : Icons.flight_takeoff),
            label: Text(_c.glide ? 'Gliding' : 'Glide'),
          ),
        ),
        const SizedBox(width: DaSpace.sm),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: context.status.error),
            onPressed: _link.isConnected
                ? () {
                    HapticFeedback.heavyImpact();
                    _link.stop();
                  }
                : null,
            icon: const Icon(Icons.stop),
            label: const Text('Stop'),
          ),
        ),
      ],
    );
  }

  static PillTone _stateTone(FlightState s) => switch (s) {
    FlightState.disarmed => PillTone.muted,
    FlightState.flapping || FlightState.glide => PillTone.ok,
    FlightState.failsafeGlide || FlightState.lowBattery => PillTone.warn,
    FlightState.failsafeCut => PillTone.error,
  };
}
