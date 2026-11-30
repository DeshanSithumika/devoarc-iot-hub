import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/account/presentation/account_screen.dart';
import '../../features/dashboard/presentation/home_screen.dart';
import '../../features/devices/presentation/add_device_screen.dart';
import '../../features/devices/presentation/device_control_screen.dart';
import '../../features/devices/presentation/device_details_screen.dart';
import '../../features/devices/presentation/devices_screen.dart';
import '../../features/marketplace/presentation/explore_screen.dart';
import '../../features/marketplace/presentation/module_details_screen.dart';
import '../../features/modules/presentation/installed_modules_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/settings/app_preferences.dart';
import '../../features/settings/presentation/settings_screen.dart';
import 'app_shell.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Device ids are 32 hex chars (DeviceRepository.newId); anything else is rejected at the router.
final _deviceIdPattern = RegExp(r'^[0-9a-f]{32}$');
final _moduleIdPattern = RegExp(r'^[a-z0-9_.-]{3,64}$');

final routerProvider = Provider<GoRouter>((ref) {
  final onboarding = ValueNotifier<bool>(ref.read(onboardingDoneProvider));
  ref.listen(onboardingDoneProvider, (_, v) => onboarding.value = v);
  ref.onDispose(onboarding.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/home',
    refreshListenable: onboarding,
    redirect: (context, state) {
      final atOnboarding = state.matchedLocation == '/onboarding';
      if (!onboarding.value && !atOnboarding) return '/onboarding';
      if (onboarding.value && atOnboarding) return '/home';
      return null;
    },
    errorBuilder: (_, s) => Scaffold(
      appBar: AppBar(),
      body: Center(child: Text('Page not found: ${s.uri.path}')),
    ),
    routes: [
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/devices', builder: (_, _) => const DevicesScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/explore', builder: (_, _) => const ExploreScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/account', builder: (_, _) => const AccountScreen())],
          ),
        ],
      ),
      // Full-screen routes above the shell.
      // `?module=<moduleId>` (from a module's page) skips the product chooser and starts that module's pairing.
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/devices/add',
        builder: (_, s) {
          final module = s.uri.queryParameters['module'];
          return AddDeviceScreen(moduleId: module != null && _moduleIdPattern.hasMatch(module) ? module : null);
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/devices/:id',
        redirect: (_, s) => _deviceIdPattern.hasMatch(s.pathParameters['id']!) ? null : '/devices',
        builder: (_, s) => DeviceDetailsScreen(deviceId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            parentNavigatorKey: _rootKey,
            path: 'control',
            builder: (_, s) => DeviceControlScreen(deviceId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/explore/:moduleId',
        redirect: (_, s) => _moduleIdPattern.hasMatch(s.pathParameters['moduleId']!) ? null : '/explore',
        builder: (_, s) => ModuleDetailsScreen(moduleId: s.pathParameters['moduleId']!),
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/account/modules', builder: (_, _) => const InstalledModulesScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/account/settings', builder: (_, _) => const SettingsScreen()),
    ],
  );
});
