import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/orbit_palette.dart';

class SetupItem {
  final String title, why;
  final bool done, optional;
  final String action;
  final Future<void> Function() onTap;
  const SetupItem({
    required this.title,
    required this.why,
    required this.done,
    required this.onTap,
    this.action = 'Allow',
    this.optional = false,
  });
}

/// The permissions and phone switches OrbitDrive needs, with a fix button for each.
List<SetupItem> setupItems(BuildContext context, WidgetRef ref) {
  final s = ref.read(orbitServicesProvider);
  final p = ref.watch(orbitPermissionsProvider);
  final n = ref.watch(orbitNotificationsProvider);
  return [
    SetupItem(
      title: 'Bluetooth',
      why: 'Find and connect to your OrbitDrive.',
      done: p.bluetooth,
      onTap: () async => s.permissions.requestBluetooth(),
    ),
    SetupItem(
      title: 'Location (while using the app)',
      why: 'Phone GPS speed and local weather. Precise location never leaves the phone; weather uses a rounded position.',
      done: p.location,
      action: p.locationPermanentlyDenied ? 'Open settings' : 'Allow',
      onTap: () async {
        if (await s.permissions.requestLocation()) await s.gps.setEnabled(true);
      },
    ),
    if (p.location)
      SetupItem(
        title: 'Phone location switched on',
        why: 'GPS speed needs Location turned on in the phone\'s quick settings.',
        done: p.locationService,
        action: 'Turn on',
        onTap: s.permissions.openLocationSettings,
      ),
    if (Platform.isAndroid)
      SetupItem(
        title: 'Show running notification',
        why: 'Android 13+: shows "OrbitDrive is running", which keeps speed updates going while you drive.',
        done: p.postNotifications,
        onTap: () async => s.permissions.requestPostNotifications(),
      ),
    if (Platform.isAndroid)
      SetupItem(
        title: 'Notification access',
        why: p.notificationAccess && !p.listenerConnected
            ? 'Allowed, but Android has not started the listener yet. Turn the switch off and on again, or restart the phone.'
            : 'Needed for notification alerts and music info. Turn on DevoArc IoT Hub in the list that opens. '
                  'If the switch is greyed out ("Restricted setting"): App info > ⋮ menu > Allow restricted settings, then try again.',
        done: p.notificationAccess && p.listenerConnected,
        optional: !n.enabled,
        action: 'Open settings',
        onTap: s.permissions.openNotificationAccess,
      ),
    if (Platform.isAndroid)
      SetupItem(
        title: 'Battery: unrestricted',
        why: 'Stops Android from pausing DevoArc IoT Hub in the background (speed and alerts stop otherwise).',
        done: p.batteryUnrestricted,
        optional: true,
        onTap: () async => s.permissions.requestBatteryUnrestricted(),
      ),
  ];
}

class SetupRow extends ConsumerWidget {
  final SetupItem item;
  const SetupRow(this.item, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      item.done ? Icons.check_circle : (item.optional ? Icons.radio_button_unchecked : Icons.error_outline),
      color: item.done ? context.oc.ok : (item.optional ? context.oc.text2 : context.oc.warn),
    ),
    title: Text(item.title + (item.optional && !item.done ? '  (optional)' : '')),
    subtitle: item.done ? null : Text(item.why, style: const TextStyle(fontSize: 12.5)),
    trailing: item.done ? null : TextButton(onPressed: item.onTap, child: Text(item.action)),
  );
}
