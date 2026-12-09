import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/logging/log.dart';
import '../../../core/storage/app_database.dart';
import '../../../device_modules/declarative/declarative_module.dart';
import '../../../device_modules/registry.dart';
import '../../devices/data/device_repository.dart';
import '../../notifications/data/event_log.dart';
import '../domain/compatibility.dart';
import '../domain/device_module.dart';
import '../domain/module_manifest.dart';
import 'module_catalog_source.dart';
import 'remote_catalog_source.dart';

/// Where the manifest that is shown/installed came from.
enum ModuleOrigin { bundled, remote }

class ModuleEntry {
  const ModuleEntry({required this.manifest, required this.state, this.installedVersion, this.reason, this.origin = ModuleOrigin.bundled});
  final ModuleManifest manifest;
  final ModuleOrigin origin;
  final ModuleInstallState state;
  final String? installedVersion;
  final String? reason;

  bool get isInstalled =>
      state == ModuleInstallState.installed || state == ModuleInstallState.updateAvailable || state == ModuleInstallState.disabled;
  bool get isActive => state == ModuleInstallState.installed || state == ModuleInstallState.updateAvailable;
}

class ModuleException implements Exception {
  ModuleException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum CatalogSyncStatus { disabled, syncing, upToDate, offline, error }

/// State of the remote (GitHub / platform) catalogue, for the Explore header.
class CatalogSync {
  const CatalogSync(this.status, {this.lastSynced, this.message, this.rejected = 0, this.publishedAt});
  final CatalogSyncStatus status;
  final DateTime? lastSynced;
  final DateTime? publishedAt;
  final String? message;

  /// Manifests dropped because of a bad checksum or signature.
  final int rejected;
}

class CatalogSyncNotifier extends Notifier<CatalogSync> {
  @override
  CatalogSync build() => ref.watch(remoteCatalogSourceProvider) == null
      ? const CatalogSync(CatalogSyncStatus.disabled)
      : const CatalogSync(CatalogSyncStatus.syncing);

  // ignore: use_setters_to_change_properties
  void set(CatalogSync s) => state = s;
}

final catalogSyncProvider = NotifierProvider<CatalogSyncNotifier, CatalogSync>(CatalogSyncNotifier.new);

final moduleCatalogSourceProvider = Provider<ModuleCatalogSource>((ref) => const BundledCatalogSource());
final platformNameProvider = Provider<String>((ref) => Platform.isIOS ? 'ios' : 'android');

/// Catalogue + installation state of every module.
class ModuleCatalog extends AsyncNotifier<List<ModuleEntry>> {
  final Set<String> _active = {};
  final Map<String, ModuleInstallState> _transient = {};
  List<ModuleManifest> _manifests = const [];

  AppDatabase get _db => ref.read(appDatabaseProvider);
  ModuleResolution _resolve(ModuleManifest m) => ModuleResolver.resolve(ref.read(moduleImplementationsProvider), m);
  DeviceModule? _impl(String id) {
    final m = _manifests.where((m) => m.moduleId == id).firstOrNull;
    return m == null ? null : _resolve(m).module;
  }

  List<ModuleManifest> _bundled = const [];
  List<ModuleManifest> _remote = const [];
  final Map<String, ModuleOrigin> _origin = {};

  ManifestVerifier get _verifier => ManifestVerifier(signingPublicKey: ref.read(appConfigProvider).manifestSigningKey);

  @override
  Future<List<ModuleEntry>> build() async {
    final source = ref.watch(moduleCatalogSourceProvider);
    final remote = ref.watch(remoteCatalogSourceProvider);
    _bundled = (await _verifier.verify(await source.load(), requireSignature: source.requiresSignature)).manifests;
    _remote = const [];
    if (remote != null) {
      // Last good remote catalogue, re-verified on every start (the cache file is not trusted).
      final cached = await remote.cached();
      if (cached != null) {
        _remote = (await _verifier.verify(cached.modules, requireSignature: true)).manifests;
        _publishSync(CatalogSyncStatus.syncing, lastSynced: cached.fetchedAt, publishedAt: cached.publishedAt);
      }
    }
    _merge();
    final entries = await _compute();
    for (final e in entries.where((e) => e.isActive)) {
      await _activate(e.manifest.moduleId);
    }
    if (remote != null) unawaited(Future.microtask(refreshRemote));
    return entries;
  }

  void _publishSync(CatalogSyncStatus st, {DateTime? lastSynced, DateTime? publishedAt, String? message, int rejected = 0}) {
    final prev = ref.read(catalogSyncProvider);
    ref.read(catalogSyncProvider.notifier).set(CatalogSync(st,
        lastSynced: lastSynced ?? prev.lastSynced,
        publishedAt: publishedAt ?? prev.publishedAt,
        message: message,
        rejected: rejected));
  }

  /// Highest verified version per module wins; on a tie the bundled copy is kept.
  void _merge() {
    final best = <String, ModuleManifest>{};
    _origin.clear();
    for (final m in _bundled) {
      best[m.moduleId] = m;
      _origin[m.moduleId] = ModuleOrigin.bundled;
    }
    for (final m in _remote) {
      final cur = best[m.moduleId];
      if (cur == null || Compatibility.isUpdate(cur.version, m.version)) {
        best[m.moduleId] = m;
        _origin[m.moduleId] = ModuleOrigin.remote;
      }
    }
    _manifests = best.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Downloads the published catalogue (GitHub or platform) and merges verified manifests.
  /// Unsigned or tampered manifests are dropped; the app keeps working offline from its cache.
  Future<void> refreshRemote() async {
    final remote = ref.read(remoteCatalogSourceProvider);
    if (remote == null) return;
    if (ref.read(appConfigProvider).manifestSigningKey.isEmpty) {
      _publishSync(CatalogSyncStatus.error, message: 'Module signing key is not configured in this build.');
      return;
    }
    _publishSync(CatalogSyncStatus.syncing);
    try {
      final r = await remote.fetch();
      final v = await _verifier.verify(r.modules, requireSignature: true);
      _remote = v.manifests;
      _merge();
      state = AsyncData(await _compute());
      _publishSync(CatalogSyncStatus.upToDate,
          lastSynced: r.fetchedAt,
          publishedAt: r.publishedAt,
          rejected: v.rejected.length,
          message: v.rejected.isEmpty ? null : '${v.rejected.length} module(s) failed verification and were ignored.');
    } on CatalogFetchException catch (e) {
      _publishSync(e.offline ? CatalogSyncStatus.offline : CatalogSyncStatus.error, message: e.message);
    } catch (e) {
      Log.e('modules', 'remote refresh failed', e);
      _publishSync(CatalogSyncStatus.error, message: 'Could not update modules.');
    }
  }

  Future<List<ModuleEntry>> _compute() async {
    final cfg = ref.read(appConfigProvider);
    final platform = ref.read(platformNameProvider);
    final installed = {for (final r in await _db.select(_db.installedModules).get()) r.moduleId: r};
    return [
      for (final m in _manifests)
        if (m.visibleIn(production: cfg.isProduction) || installed.containsKey(m.moduleId))
          _entry(m, installed[m.moduleId], cfg.coreVersion, platform),
    ];
  }

  ModuleEntry _entry(ModuleManifest m, InstalledModuleRow? row, String coreVersion, String platform) {
    final r = _resolve(m);
    final compat = Compatibility.check(
      m,
      coreVersion: coreVersion,
      platform: platform,
      hasImplementation: r.module != null,
      implementationProblem: r.problem,
    );
    final origin = _origin[m.moduleId] ?? ModuleOrigin.bundled;
    final transient = _transient[m.moduleId];
    if (transient != null) return ModuleEntry(manifest: m, state: transient, installedVersion: row?.version, origin: origin);
    if (!compat.compatible) {
      return ModuleEntry(
          manifest: m, state: ModuleInstallState.incompatible, installedVersion: row?.version, reason: compat.reason, origin: origin);
    }
    if (row == null) return ModuleEntry(manifest: m, state: ModuleInstallState.available, origin: origin);
    if (!row.enabled) return ModuleEntry(manifest: m, state: ModuleInstallState.disabled, installedVersion: row.version, origin: origin);
    if (Compatibility.isUpdate(row.version, m.version)) {
      return ModuleEntry(manifest: m, state: ModuleInstallState.updateAvailable, installedVersion: row.version, origin: origin);
    }
    return ModuleEntry(manifest: m, state: ModuleInstallState.installed, installedVersion: row.version, origin: origin);
  }

  ModuleManifest _manifest(String id) =>
      _manifests.firstWhere((m) => m.moduleId == id, orElse: () => throw ModuleException('Unknown module $id'));

  Future<void> _refresh() async => state = AsyncData(await _compute());

  /// Installs (or updates) a module: re-checks compatibility, records the verified manifest version
  /// and checksum, then activates the precompiled implementation.
  Future<void> install(String moduleId) async {
    final m = _manifest(moduleId);
    if (!m.installableIn(production: ref.read(appConfigProvider).isProduction)) {
      throw ModuleException('${m.name} is not available for installation');
    }
    final compat = Compatibility.check(
      m,
      coreVersion: ref.read(appConfigProvider).coreVersion,
      platform: ref.read(platformNameProvider),
      hasImplementation: _resolve(m).module != null,
      implementationProblem: _resolve(m).problem,
    );
    if (!compat.compatible) throw ModuleException(compat.reason!);
    // Anti-rollback: an older (even validly signed) manifest never replaces a newer installed one.
    final row = await (_db.select(_db.installedModules)..where((t) => t.moduleId.equals(moduleId))).getSingleOrNull();
    if (row != null && Compatibility.isUpdate(m.version, row.version)) {
      throw ModuleException('Version ${m.version} is older than the installed ${row.version}.');
    }
    _transient[moduleId] = ModuleInstallState.downloading;
    await _refresh();
    try {
      await _db
          .into(_db.installedModules)
          .insertOnConflictUpdate(
            InstalledModulesCompanion.insert(
              moduleId: moduleId,
              version: m.version,
              checksum: m.checksum,
              installedAt: DateTime.now(),
              enabled: const Value(true),
            ),
          );
      _transient.remove(moduleId);
      await _activate(moduleId);
      await ref.read(eventLogProvider).add(EventKind.moduleInstalled, '${m.name} module installed', body: 'Version ${m.version}');
    } catch (e) {
      Log.e('modules', 'install $moduleId failed', e);
      _transient[moduleId] = ModuleInstallState.failed;
      rethrow;
    } finally {
      await _refresh();
    }
  }

  Future<void> setEnabled(String moduleId, bool enabled) async {
    await (_db.update(
      _db.installedModules,
    )..where((t) => t.moduleId.equals(moduleId))).write(InstalledModulesCompanion(enabled: Value(enabled)));
    enabled ? await _activate(moduleId) : await _deactivate(moduleId);
    await _refresh();
  }

  /// Removing a module that still has devices would orphan them, so it is refused.
  Future<void> uninstall(String moduleId) async {
    final devices = await ref.read(deviceRepositoryProvider).forModule(moduleId);
    if (devices.isNotEmpty) {
      throw ModuleException('Remove the ${devices.length} device(s) that use this module first.');
    }
    await _deactivate(moduleId);
    await (_db.delete(_db.installedModules)..where((t) => t.moduleId.equals(moduleId))).go();
    _transient.remove(moduleId);
    await ref.read(eventLogProvider).add(EventKind.moduleRemoved, '${_manifest(moduleId).name} module removed');
    await _refresh();
  }

  Future<void> _activate(String id) async {
    final impl = _impl(id);
    if (impl == null || !_active.add(id)) return;
    try {
      await impl.activate(ref);
    } catch (e) {
      Log.e('modules', 'activate $id failed', e);
      _active.remove(id);
    }
  }

  Future<void> _deactivate(String id) async {
    final impl = _impl(id);
    if (impl == null || !_active.remove(id)) return;
    await impl.deactivate(ref);
  }
}

final moduleCatalogProvider = AsyncNotifierProvider<ModuleCatalog, List<ModuleEntry>>(ModuleCatalog.new);

/// Installed + enabled modules, for the device flows.
final activeModulesProvider = Provider<List<ModuleEntry>>(
  (ref) => ref.watch(moduleCatalogProvider).value?.where((e) => e.isActive).toList() ?? const [],
);

final moduleEntryProvider = Provider.family<ModuleEntry?, String>((ref, id) {
  final list = ref.watch(moduleCatalogProvider).value;
  if (list == null) return null;
  for (final e in list) {
    if (e.manifest.moduleId == id) return e;
  }
  return null;
});
