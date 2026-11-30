import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/orbit_providers.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/setup_checklist.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/presentation/widgets/ui_kit.dart';

/// Pairing step 1 - permissions: each permission explained and requested on its own. State refreshes automatically
/// when the user comes back from system settings (OrbitServices.onResume).
class PermissionsScreen extends ConsumerWidget {
  const PermissionsScreen({super.key, required this.onContinue, this.onCancel, this.stepper});
  final VoidCallback onContinue;
  final VoidCallback? onCancel;
  final PreferredSizeWidget? stepper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(orbitPermissionsProvider);
    final items = setupItems(context, ref);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Before pairing'),
        leading: onCancel == null ? null : IconButton(icon: const Icon(Icons.close), tooltip: 'Cancel', onPressed: onCancel),
        bottom: stepper,
      ),
      body: OrbitScope(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(
                'OrbitDrive needs a few permissions. Each one is explained below; you can change them later in Settings.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [for (final i in items) SetupRow(i)]),
              ),
            ),
            if (Platform.isIOS)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('iPhone'),
                  subtitle: Text('iOS does not let apps read other apps\' notifications or music. Speed, time and weather work.'),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: p.bluetooth ? onContinue : null,
                child: Text(p.bluetooth ? 'Find my OrbitDrive' : 'Allow Bluetooth to continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
