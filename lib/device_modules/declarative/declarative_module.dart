import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/device_link.dart';
import '../../features/devices/domain/registered_device.dart';
import '../../features/modules/domain/device_module.dart';
import '../../features/modules/domain/module_manifest.dart';
import 'runtime/declarative_link.dart';
import 'spec/runtime_spec.dart';
import 'ui/declarative_home.dart';
import 'ui/declarative_pairing.dart';
import 'ui/module_icons.dart';

/// A module described entirely by its manifest's `runtime` section and run by the app's module
/// player. Publishing such a module to the catalogue needs no app update.
class DeclarativeModule extends DeviceModule {
  DeclarativeModule(this.manifest, this.spec);

  final ModuleManifest manifest;
  final RuntimeSpec spec;

  @override
  String get moduleId => manifest.moduleId;

  @override
  IconData get icon => moduleIcon(spec.icon);

  @override
  Widget buildPairingFlow(BuildContext context) => DeclarativePairingFlow(manifest: manifest, spec: spec);

  @override
  Widget buildDeviceHome(BuildContext context, RegisteredDevice device) =>
      DeclarativeHomeScreen(device: device, manifest: manifest, spec: spec);

  @override
  Stream<LinkStatus> watchStatus(Ref ref, RegisteredDevice device) => DeclarativeStatusHub.instance.watch(device.id);

  @override
  Future<void> onDeviceRemoved(Ref ref, RegisteredDevice device) async => DeclarativeStatusHub.instance.forget(device.id);
}

/// Outcome of looking for code that can run a manifest.
class ModuleResolution {
  const ModuleResolution(this.module, [this.problem]);
  final DeviceModule? module;

  /// Why [module] is null, in words for the user.
  final String? problem;
}

/// Finds the module for [m]: the built-in implementation when this app has one, otherwise the
/// module player when the manifest carries a valid declarative `runtime`.
abstract final class ModuleResolver {
  static final _cache = <String, ModuleResolution>{};

  static ModuleResolution resolve(Map<String, DeviceModule> builtIns, ModuleManifest m) {
    final builtIn = builtIns[m.moduleId];
    if (builtIn != null) return ModuleResolution(builtIn);
    if (!RuntimeSpec.isDeclarative(m.runtime)) {
      // A manifest without a module definition can only activate code that ships in the app.
      return const ModuleResolution(null, 'This module needs a newer version of the app.');
    }
    return _cache.putIfAbsent('${m.moduleId}@${m.checksum}', () {
      try {
        return ModuleResolution(DeclarativeModule(m, RuntimeSpec.parse(m.runtime)));
      } on SpecException catch (e) {
        final newer = e.path == 'runtime.specVersion' && e.message.contains('newer version');
        return ModuleResolution(
          null,
          newer ? 'This module needs a newer version of the app.' : 'This module\'s definition is invalid ($e).',
        );
      }
    });
  }
}
