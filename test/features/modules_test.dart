import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:devoarc_iot_hub/app/configuration/app_config.dart';
import 'package:devoarc_iot_hub/core/api/api_client.dart';
import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/core/security/integrity.dart';
import 'package:devoarc_iot_hub/core/storage/app_database.dart';
import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:devoarc_iot_hub/device_modules/registry.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:devoarc_iot_hub/features/devices/domain/registered_device.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_catalog_source.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_repository.dart';
import 'package:devoarc_iot_hub/features/modules/domain/compatibility.dart';
import 'package:devoarc_iot_hub/features/modules/domain/device_module.dart';
import 'package:devoarc_iot_hub/features/modules/domain/module_manifest.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:devoarc_iot_hub/features/devices/presentation/device_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> manifest(String id, {String version = '1.0.0', String status = 'RELEASED', String minCore = '1.0.0'}) {
  final m = <String, Object?>{
    'moduleId': id,
    'productId': 'p-$id',
    'name': 'Module $id',
    'category': 'Test',
    'tagline': 't',
    'description': 'd',
    'version': version,
    'minimumCoreVersion': minCore,
    'supportedPlatforms': ['android', 'ios'],
    'supportedDeviceModels': ['M1'],
    'releaseStatus': status,
  };
  m['checksum'] = Integrity.jsonChecksum(m);
  return m;
}

class FakeSource implements ModuleCatalogSource {
  FakeSource(this.items);
  List<Map<String, Object?>> items;
  @override
  bool get requiresSignature => false;
  @override
  Future<List<Map<String, Object?>>> load() async => items;
}

class FakeModule extends DeviceModule {
  FakeModule(this.moduleId);
  @override
  final String moduleId;
  int activations = 0, deactivations = 0;
  @override
  IconData get icon => Icons.abc;
  @override
  Future<void> activate(Ref ref) async => activations++;
  @override
  Future<void> deactivate(Ref ref) async => deactivations++;
  @override
  Widget buildDeviceHome(BuildContext context, RegisteredDevice device) => const SizedBox();
  @override
  Widget buildPairingFlow(BuildContext context) => const SizedBox();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bundled catalogue', () {
    test('every manifest in assets/modules/catalog.json passes verification and parses', () async {
      final raw = jsonDecode(File('assets/modules/catalog.json').readAsStringSync()) as Map<String, Object?>;
      final list = [for (final m in raw['modules']! as List<Object?>) (m! as Map).cast<String, Object?>()];
      final v = await const ManifestVerifier().verify(list, requireSignature: false);
      expect(v.rejected, isEmpty, reason: 'run: dart run tool/seal_manifests.dart');
      expect(v.manifests.map((m) => m.moduleId), containsAll(['devoarc.orbitdrive', 'devoarc.bodycam']));
    });

    test('every customer-visible bundled module has a precompiled implementation', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final impls = c.read(moduleImplementationsProvider);
      final raw = jsonDecode(File('assets/modules/catalog.json').readAsStringSync()) as Map<String, Object?>;
      for (final m in raw['modules']! as List<Object?>) {
        final mm = ModuleManifest.fromJson((m! as Map).cast<String, Object?>());
        if (mm.visibleIn(production: false)) expect(impls.containsKey(mm.moduleId), isTrue, reason: mm.moduleId);
      }
    });
  });

  group('ManifestVerifier', () {
    test('rejects tampered, duplicate and unsigned manifests', () async {
      final good = manifest('a');
      final tampered = {...manifest('b'), 'version': '9.9.9'};
      final v = await const ManifestVerifier().verify([good, tampered, manifest('a')], requireSignature: false);
      expect(v.manifests.map((m) => m.moduleId), ['a']);
      expect(v.rejected.map((r) => r.reason), containsAll(['checksum mismatch', 'duplicate moduleId']));

      final signed = await const ManifestVerifier().verify([good], requireSignature: true);
      expect(signed.manifests, isEmpty, reason: 'no signing key configured → reject');
    });

    test('accepts a manifest signed with the platform key', () async {
      final algo = Ed25519();
      final kp = await algo.newKeyPair();
      final pk = base64Encode((await kp.extractPublicKey()).bytes);
      final m = manifest('signed');
      final sig = await algo.sign(utf8.encode(Integrity.canonicalJson(m)), keyPair: kp);
      final v = await ManifestVerifier(signingPublicKey: pk).verify([
        {...m, 'signature': base64Encode(sig.bytes)},
      ], requireSignature: true);
      expect(v.manifests.single.moduleId, 'signed');
    });
  });

  group('Compatibility', () {
    final m = ModuleManifest.fromJson(manifest('x', minCore: '1.2.0'));
    test('core version, platform and implementation are all required', () {
      expect(Compatibility.check(m, coreVersion: '1.2.0', platform: 'ios', hasImplementation: true).compatible, isTrue);
      expect(Compatibility.check(m, coreVersion: '1.1.9', platform: 'ios', hasImplementation: true).reason, contains('Update the app'));
      expect(Compatibility.check(m, coreVersion: '2.0.0', platform: 'web', hasImplementation: true).compatible, isFalse);
      expect(Compatibility.check(m, coreVersion: '2.0.0', platform: 'ios', hasImplementation: false).reason, contains('newer version'));
    });
    test('update detection', () {
      expect(Compatibility.isUpdate('1.0.0', '1.0.1'), isTrue);
      expect(Compatibility.isUpdate('1.10.0', '1.9.9'), isFalse);
    });
  });

  group('Module lifecycle', () {
    late ProviderContainer c;
    late FakeSource source;
    late FakeModule a;
    late AppDatabase db;

    ProviderContainer make({bool production = false}) {
      db = AppDatabase(NativeDatabase.memory());
      a = FakeModule('a');
      return ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          secureStoreProvider.overrideWithValue(MemorySecureStore()),
          moduleCatalogSourceProvider.overrideWithValue(source),
          platformNameProvider.overrideWithValue('android'),
          moduleImplementationsProvider.overrideWithValue({'a': a, 't': FakeModule('t')}),
          appConfigProvider.overrideWithValue(
            AppConfig(environment: production ? 'production' : 'development', apiBaseUrl: '', coreVersion: '1.0.0', manifestSigningKey: ''),
          ),
        ],
      );
    }

    setUp(() {
      source = FakeSource([manifest('a'), manifest('noimpl'), manifest('draft', status: 'DRAFT'), manifest('t', status: 'TESTING')]);
      c = make();
    });
    tearDown(() async {
      c.dispose();
      await db.close();
    });

    ModuleEntry entry(List<ModuleEntry> l, String id) => l.firstWhere((e) => e.manifest.moduleId == id);

    test('states: available, incompatible without implementation, drafts hidden', () async {
      final l = await c.read(moduleCatalogProvider.future);
      expect(entry(l, 'a').state, ModuleInstallState.available);
      expect(entry(l, 'noimpl').state, ModuleInstallState.incompatible);
      expect(l.any((e) => e.manifest.moduleId == 'draft'), isFalse);
      expect(entry(l, 't').state, ModuleInstallState.available, reason: 'TESTING visible in development');
    });

    test('TESTING modules are hidden and not installable in production', () async {
      c.dispose();
      await db.close();
      c = make(production: true);
      final l = await c.read(moduleCatalogProvider.future);
      expect(l.any((e) => e.manifest.moduleId == 't'), isFalse);
      await expectLater(c.read(moduleCatalogProvider.notifier).install('t'), throwsA(isA<ModuleException>()));
    });

    test('install activates; disable deactivates; enable reactivates', () async {
      await c.read(moduleCatalogProvider.future);
      final n = c.read(moduleCatalogProvider.notifier);
      await n.install('a');
      expect(entry(c.read(moduleCatalogProvider).value!, 'a').state, ModuleInstallState.installed);
      expect(a.activations, 1);
      await n.setEnabled('a', false);
      expect(entry(c.read(moduleCatalogProvider).value!, 'a').state, ModuleInstallState.disabled);
      expect(a.deactivations, 1);
      await n.setEnabled('a', true);
      expect(a.activations, 2);
    });

    test('a module with no app code but a valid declarative runtime is installable', () async {
      final runtime = {
        'kind': 'declarative',
        'specVersion': 1,
        'transport': {'type': 'ble', 'service': '6f1a0001-7b8e-4d3c-9a51-b7e1f1a5b001', 'namePrefix': 'Lamp'},
        'state': {'on': {'type': 'bool'}},
        'screen': [
          {'type': 'toggle', 'bind': 'on', 'label': 'Power'},
        ],
      };
      Map<String, Object?> withRuntime(String id, Object? r) {
        final m = manifest(id)..remove('checksum');
        m['runtime'] = r;
        m['checksum'] = Integrity.jsonChecksum(m);
        return m;
      }

      source.items = [...source.items, withRuntime('lamp', runtime), withRuntime('broken', {...runtime, 'screen': 'x'})];
      c.invalidate(moduleCatalogProvider);
      final l = await c.read(moduleCatalogProvider.future);
      expect(entry(l, 'lamp').state, ModuleInstallState.available);
      expect(entry(l, 'broken').state, ModuleInstallState.incompatible);
      expect(entry(l, 'broken').reason, contains('definition is invalid'));
      await c.read(moduleCatalogProvider.notifier).install('lamp');
      expect(entry(c.read(moduleCatalogProvider).value!, 'lamp').state, ModuleInstallState.installed);
      expect(c.read(moduleImplProvider('lamp'))?.moduleId, 'lamp');
    });

    test('incompatible module cannot be installed', () async {
      await c.read(moduleCatalogProvider.future);
      await expectLater(c.read(moduleCatalogProvider.notifier).install('noimpl'), throwsA(isA<ModuleException>()));
    });

    test('newer manifest shows update available; installing updates the recorded version', () async {
      await c.read(moduleCatalogProvider.future);
      await c.read(moduleCatalogProvider.notifier).install('a');
      source.items = [manifest('a', version: '1.1.0')];
      c.invalidate(moduleCatalogProvider);
      final l = await c.read(moduleCatalogProvider.future);
      expect(entry(l, 'a').state, ModuleInstallState.updateAvailable);
      expect(entry(l, 'a').installedVersion, '1.0.0');
      await c.read(moduleCatalogProvider.notifier).install('a');
      expect(entry(c.read(moduleCatalogProvider).value!, 'a').state, ModuleInstallState.installed);
    });

    test('uninstall is refused while devices use the module', () async {
      await c.read(moduleCatalogProvider.future);
      final n = c.read(moduleCatalogProvider.notifier);
      await n.install('a');
      final d = await c
          .read(deviceRepositoryProvider)
          .register(const PairedDevice(moduleId: 'a', name: 'X', model: 'M1', hardwareId: 'hw', transport: DeviceTransport.ble));
      await expectLater(n.uninstall('a'), throwsA(isA<ModuleException>()));
      await c.read(deviceRepositoryProvider).remove(d.id);
      await n.uninstall('a');
      expect(entry(c.read(moduleCatalogProvider).value!, 'a').state, ModuleInstallState.available);
    });
  });
}
