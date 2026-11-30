import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_manager.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/data/ble_protocol.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/domain/dashboard_data.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/device_control.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/section_card.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/setup_checklist.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/media_controls.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/timer_sheet.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/trip_card.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/wifi_setup_screen.dart';
import 'package:devoarc_iot_hub/app/theme/tokens.dart';

/// SCREEN 3 - home: device hero (link, battery, Wi-Fi, power mode), quick actions, setup problems,
/// then live speed, weather, media and notifications.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static String ago(DateTime? t) {
    if (t == null) return '-';
    final s = DateTime.now().difference(t).inSeconds;
    return s < 60
        ? '${s}s ago'
        : s < 3600
        ? '${s ~/ 60} min ago'
        : '${s ~/ 3600} h ago';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(orbitLinkProvider), gps = ref.watch(orbitGpsProvider), w = ref.watch(orbitWeatherProvider);
    final media = ref.watch(orbitMediaProvider), notif = ref.watch(orbitNotificationsProvider), sync = ref.watch(orbitSyncProvider);
    final perm = ref.watch(orbitPermissionsProvider);
    final ctl = DeviceControl.of(ref);
    final wifi = ref.watch(orbitDeviceWifiProvider), timer = ref.watch(orbitTimerProvider);
    final missing = setupItems(context, ref).where((i) => !i.done && !i.optional).toList();
    return RefreshIndicator(
      onRefresh: () async {
        await l.refreshStatus();
        await perm.refresh();
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const _Hero(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                QuickAction(
                  Icons.my_location,
                  'Find',
                  ctl.available ? () => _run(context, ctl.command(OrbitCommand.identify), 'Look at your OrbitDrive', ctl) : null,
                ),
                QuickAction(Icons.chat_bubble_outline, 'Message', ctl.available ? () => _message(context, ctl) : null),
                QuickAction(Icons.timer_outlined, timer.left == null ? 'Timer' : mmss(timer.left!), () => showTimerSheet(context)),
                QuickAction(
                  Icons.sync,
                  'Sync',
                  ctl.available ? () => _run(context, ctl.command(OrbitCommand.syncNow), 'Refreshing time and weather', ctl) : null,
                ),
              ],
            ),
          ),
          if (l.ready && l.deviceConfig.isNotEmpty && wifi.savedSsid.isEmpty && wifi.hotspotSsid.isEmpty)
            Card(
              color: context.oc.accentSoft,
              child: ListTile(
                leading: Icon(Icons.wifi, color: context.oc.accent),
                title: const Text('Connect OrbitDrive to Wi-Fi'),
                subtitle: const Text('Time and weather without your phone, plus remote control from this app.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WifiSetupScreen())),
              ),
            ),
          if (perm.loaded && missing.isNotEmpty)
            SectionCard(title: 'Finish setup', icon: Icons.warning_amber_rounded, children: [for (final i in missing) SetupRow(i)]),
          if (l.phase == LinkPhase.pairing)
            Card(
              color: context.oc.warn.withValues(alpha: 0.10),
              child: ListTile(
                leading: Icon(Icons.pin_outlined, color: context.oc.warn),
                title: const Text('Enter the pairing code'),
                subtitle: const Text('Type the 6-digit code shown on the OrbitDrive into the pairing request on your phone.'),
              ),
            ),
          const SectionLabel('Live'),
          SpeedCard(
            running: gps.running,
            enabled: gps.wanted && gps.running,
            sample: gps.latest,
            error: gps.error,
            mph: l.deviceConfig['unit'] == 'mph',
            onToggle: gps.setEnabled,
          ),
          const TripCard(),
          SectionCard(
            title: 'Weather',
            icon: Icons.cloud_outlined,
            trailing: FreshnessBadge(
              w.current == null
                  ? (perm.location ? Freshness.waiting : Freshness.off)
                  : DateTime.now().difference(w.current!.time) > const Duration(minutes: 30)
                  ? Freshness.stale
                  : Freshness.live,
              liveLabel: 'Current',
            ),
            children: [
              if (w.current == null)
                Text(w.error ?? (perm.location ? 'Waiting for location…' : 'Needs location permission.'))
              else ...[
                Row(
                  children: [
                    Readout('${w.current!.tempC.toStringAsFixed(0)}°', size: 48),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text('${w.current!.text}\nObserved ${ago(w.current!.time)}', style: TextStyle(color: context.oc.text2)),
                    ),
                  ],
                ),
                if (w.error != null) Text(w.error!, style: TextStyle(color: context.oc.warn)),
              ],
              const SizedBox(height: 4),
              Text('Weather data by Open-Meteo.com', style: TextStyle(color: context.oc.text2, fontSize: 11)),
            ],
          ),
          SectionCard(
            title: 'Media',
            icon: Icons.music_note,
            children: [
              if (!Platform.isAndroid)
                const Text('Not available on iPhone.')
              else if (!perm.notificationAccess)
                const Text('Needs notification access (see Settings).')
              else if (media.current.isEmpty)
                const Text('Nothing playing. Start music in any app.')
              else ...[
                Text(media.current.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                Text(
                  media.current.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.oc.text2),
                ),
                MediaControls(media: media),
              ],
            ],
          ),
          SectionCard(
            title: 'Notifications',
            icon: Icons.notifications_none,
            children: [
              if (!Platform.isAndroid)
                const Text('Not available on iPhone.')
              else if (!notif.enabled)
                const Text('Forwarding is off. Turn it on in Settings.')
              else if (!perm.notificationAccess)
                Text('Forwarding is on, but notification access is not allowed yet.', style: TextStyle(color: context.oc.warn))
              else ...[
                KeyValue(
                  notif.current.call ? 'Incoming call' : 'Unread alerts',
                  notif.current.call ? (notif.current.caller.isEmpty ? 'Call' : notif.current.caller) : '${notif.current.count}',
                ),
                if (notif.current.app.isNotEmpty) KeyValue('Latest from', notif.current.app),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text(
              textAlign: TextAlign.center,
              'Last sent to device ${ago(sync.lastSend)} · ${l.txMessages} messages${l.txErrors + l.deviceErrors > 0 ? ' · ${l.txErrors + l.deviceErrors} errors' : ''}',
              style: TextStyle(color: context.oc.text2, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _run(BuildContext context, Future<bool> f, String? ok, DeviceControl ctl) async {
    final r = await f;
    if (!context.mounted) return;
    if (!r) {
      toast(context, ctl.available && ctl.lastRejection != null ? 'Not sent: ${ctl.lastRejection}' : 'Not sent: OrbitDrive not connected');
    } else if (ok != null) {
      toast(context, ok);
    }
  }

  static Future<void> _message(BuildContext context, DeviceControl ctl) async {
    final t = await askMessage(context);
    if (t == null || !context.mounted) return;
    await _run(context, ctl.message(t), 'Message shown on OrbitDrive', ctl);
  }
}

class _Hero extends ConsumerWidget {
  const _Hero();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(orbitLinkProvider), wifi = ref.watch(orbitDeviceWifiProvider);
    final ctl = DeviceControl.of(ref);
    final p = (l.deviceStatus['power'] as Map?) ?? const {};
    final pct = (p['pct'] as num?)?.toInt();
    final measured = p['measured'] as bool? ?? false;
    final charging = p['state'] == 'charging';
    final pm = PowerMode.from(p['pm']);
    final (label, color) = switch (l.phase) {
      LinkPhase.ready => ('Connected over Bluetooth', context.oc.ok),
      LinkPhase.pairing => ('Waiting for pairing code', context.oc.warn),
      LinkPhase.connecting || LinkPhase.reconnecting => ('Connecting…', context.oc.warn),
      LinkPhase.failed => ('Connection failed', context.oc.err),
      LinkPhase.idle => (
        ctl.lan.loggedIn ? 'Controlled over Wi-Fi' : 'Not connected',
        ctl.lan.loggedIn ? context.oc.accent : context.oc.text2,
      ),
    };
    final chips = <Widget>[
      if (l.ready && measured)
        StatusPill('${pct ?? '-'}%', (pct ?? 100) < 20 ? context.oc.warn : context.oc.text2, icon: batteryIcon(pct, charging: charging)),
      if (l.ready && !measured && p.isNotEmpty) StatusPill('USB power', context.oc.text2, icon: Icons.power),
      if (l.ready && wifi.mode != WifiMode.off)
        StatusPill(
          wifi.state == WifiLinkState.connected ? (wifi.onHotspot ? 'Hotspot' : 'Wi-Fi') : wifi.state.label,
          wifi.state == WifiLinkState.connected ? context.oc.accent : context.oc.text2,
          icon: wifi.state == WifiLinkState.connected ? wifiIcon(wifi.rssi) : Icons.wifi_off,
        ),
      if (l.ready && p.isNotEmpty) StatusPill(pm.label, context.oc.text2, icon: Icons.eco_outlined),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(DaRadius.lg),
        gradient: LinearGradient(
          colors: [Color.alphaBlend(context.oc.accent.withValues(alpha: 0.10), context.oc.bg3), context.oc.bg2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: context.oc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LinkRing(color: color, active: l.ready),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.deviceName ?? 'OrbitDrive',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontFamily: DaFonts.display),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(color: color, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    if (l.ready && l.rssi != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          SignalBars(l.rssi, size: 14),
                          const SizedBox(width: 8),
                          Text(
                            '${SignalBars.quality(l.rssi)} · ${l.rssi} dBm',
                            style: TextStyle(color: context.oc.text2, fontSize: 12, fontFeatures: DaFonts.tabular),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (chips.isNotEmpty) ...[const SizedBox(height: 14), Wrap(spacing: 6, runSpacing: 6, children: chips)],
        ],
      ),
    );
  }
}

/// Round device glyph with a status-coloured orbit ring.
class _LinkRing extends StatelessWidget {
  const _LinkRing({required this.color, required this.active});
  final Color color;
  final bool active;
  @override
  Widget build(BuildContext context) => Container(
    width: 64,
    height: 64,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color.withValues(alpha: active ? 0.9 : 0.4), width: 2),
    ),
    child: const OrbitBadge(size: 52),
  );
}

/// Freshness of the phone-GPS speed. Stale after 3 s, matching the device's own rule
/// (docs/08_BLE_PROTOCOL.md "Stale speed").
Freshness speedFreshness({required bool running, required SpeedSample? sample, DateTime? now}) {
  if (!running) return Freshness.off;
  if (sample == null || sample.mps == null) return Freshness.waiting;
  return (now ?? DateTime.now()).difference(sample.fixTime) > const Duration(seconds: 3) ? Freshness.stale : Freshness.live;
}

/// Phone-GPS speed in the device's unit, with live / stale / waiting / off state.
class SpeedCard extends StatelessWidget {
  const SpeedCard({
    super.key,
    required this.running,
    required this.enabled,
    required this.sample,
    required this.mph,
    required this.onToggle,
    this.error,
    this.now,
  });
  final bool running, enabled, mph;
  final SpeedSample? sample;
  final String? error;
  final ValueChanged<bool> onToggle;

  /// Test hook for the clock.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final s = sample;
    final hasFix = s != null && s.mps != null;
    final fresh = speedFreshness(running: running, sample: s, now: now);
    final value = !running ? '–' : (!hasFix ? '––' : (s.mps! * (mph ? 2.2369363 : 3.6)).round().toString());
    final note = !running
        ? 'GPS is off'
        : !hasFix
        ? 'Waiting for GPS. Go outside or near a window.'
        : fresh == Freshness.stale
        ? 'No new GPS fix for ${(now ?? DateTime.now()).difference(s.fixTime).inSeconds} s'
        : 'GPS accuracy ±${s.accuracyM.round()} m';
    return SectionCard(
      title: 'Speed',
      icon: Icons.speed,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FreshnessBadge(fresh),
          const SizedBox(width: 4),
          Switch(value: enabled, onChanged: onToggle),
        ],
      ),
      children: [
        Center(
          child: Semantics(
            label: hasFix && running ? '$value ${mph ? 'miles per hour' : 'kilometres per hour'}' : note,
            excludeSemantics: true,
            child: Readout(value, unit: mph ? 'mph' : 'km/h', color: fresh == Freshness.stale ? context.oc.text2 : null),
          ),
        ),
        const SizedBox(height: DaSpace.sm),
        Center(
          child: Text(note, style: TextStyle(color: (s?.accuracyM ?? 0) > 20 ? context.oc.warn : context.oc.text2, fontSize: 12.5)),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Center(
              child: Text(error!, style: TextStyle(color: context.oc.err)),
            ),
          ),
        const SizedBox(height: DaSpace.md),
        Text(
          'From your phone\'s GPS. Informational only, not a replacement for the vehicle speedometer.',
          style: TextStyle(color: context.oc.text2, fontSize: 11.5),
        ),
      ],
    );
  }
}
