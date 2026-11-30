import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-secret UI preferences. Overridden in main() with the loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override in main'));

class OnboardingDone extends Notifier<bool> {
  static const _key = 'hub.onboardingDone';
  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool(_key) ?? false;

  Future<void> complete() async {
    await ref.read(sharedPreferencesProvider).setBool(_key, true);
    state = true;
  }
}

final onboardingDoneProvider = NotifierProvider<OnboardingDone, bool>(OnboardingDone.new);

class ThemeModeSetting extends Notifier<ThemeMode> {
  static const _key = 'hub.themeMode';
  @override
  ThemeMode build() => ThemeMode.values.asNameMap()[ref.watch(sharedPreferencesProvider).getString(_key)] ?? ThemeMode.dark;

  Future<void> set(ThemeMode m) async {
    await ref.read(sharedPreferencesProvider).setString(_key, m.name);
    state = m;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeSetting, ThemeMode>(ThemeModeSetting.new);
