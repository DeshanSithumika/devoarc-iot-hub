import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/widgets/da_widgets.dart';
import '../app_preferences.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: contentInsets(context, bottom: DaSpace.xxl),
        children: [
          const SectionHeader(
            'Appearance',
            padding: EdgeInsets.only(top: DaSpace.md, bottom: DaSpace.sm),
          ),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
                ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto_outlined)),
              ],
              selected: {mode},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                ref.read(themeModeProvider.notifier).set(s.first);
              },
            ),
          ),
          const SectionHeader(
            'Privacy',
            padding: EdgeInsets.only(top: DaSpace.xl, bottom: DaSpace.sm),
          ),
          const DaGroup(
            children: [
              ListTile(
                leading: Icon(Icons.lock_outline),
                title: Text('Device credentials'),
                subtitle: Text('Device tokens and Wi-Fi passwords are kept in the phone\'s secure storage (Keychain / Android Keystore).'),
              ),
              ListTile(
                leading: Icon(Icons.phone_iphone),
                title: Text('Data stays on this phone'),
                subtitle: Text(
                  'Without a DevoArc account nothing is uploaded. Some modules use other services, e.g. OrbitDrive fetches weather from Open-Meteo.',
                ),
              ),
              ListTile(
                leading: Icon(Icons.verified_outlined),
                title: Text('Verified modules only'),
                subtitle: Text('Modules from the online catalogue are activated only when their signature and checksum verify.'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
