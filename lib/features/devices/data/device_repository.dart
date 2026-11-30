import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_link.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/secure_store.dart';
import '../domain/registered_device.dart';

/// Device registry. In local mode devices are registered on this phone only (ownership = local);
/// once the platform backend exists, [OwnershipVerifier] confirms ownership server-side.
class DeviceRepository {
  DeviceRepository(this._db, this._secrets);
  final AppDatabase _db;
  final SecureStore _secrets;

  static final _rand = Random.secure();
  static String newId() => List.generate(16, (_) => _rand.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  Stream<List<RegisteredDevice>> watchAll() =>
      (_db.select(_db.devices)..orderBy([(d) => OrderingTerm.desc(d.createdAt)])).watch().map((rows) => rows.map(_map).toList());

  Stream<RegisteredDevice?> watch(String id) =>
      (_db.select(_db.devices)..where((d) => d.id.equals(id))).watchSingleOrNull().map((r) => r == null ? null : _map(r));

  Future<RegisteredDevice?> get(String id) async {
    final r = await (_db.select(_db.devices)..where((d) => d.id.equals(id))).getSingleOrNull();
    return r == null ? null : _map(r);
  }

  Future<List<RegisteredDevice>> forModule(String moduleId) async =>
      (await (_db.select(_db.devices)..where((d) => d.moduleId.equals(moduleId))).get()).map(_map).toList();

  /// Registers a paired device. Re-pairing the same hardware updates the existing record instead
  /// of creating a duplicate.
  Future<RegisteredDevice> register(PairedDevice p) async {
    final existing = await (_db.select(
      _db.devices,
    )..where((d) => d.moduleId.equals(p.moduleId) & d.hardwareId.equals(p.hardwareId))).getSingleOrNull();
    final id = existing?.id ?? newId();
    final name = _cleanName(p.name);
    await _db
        .into(_db.devices)
        .insertOnConflictUpdate(
          DevicesCompanion.insert(
            id: id,
            moduleId: p.moduleId,
            name: existing?.name ?? name,
            model: p.model,
            hardwareId: p.hardwareId,
            transport: p.transport.name,
            firmwareVersion: Value(p.firmwareVersion ?? existing?.firmwareVersion),
            ownership: Value(existing?.ownership ?? Ownership.local.name),
            createdAt: existing?.createdAt ?? DateTime.now(),
            lastConnectedAt: Value(DateTime.now()),
          ),
        );
    for (final e in p.secrets.entries) {
      await _secrets.write(DeviceSecrets.key(id, e.key), e.value);
    }
    return (await get(id))!;
  }

  Future<void> rename(String id, String name) =>
      (_db.update(_db.devices)..where((d) => d.id.equals(id))).write(DevicesCompanion(name: Value(_cleanName(name))));

  /// Records facts reported by a live connection.
  Future<void> recordConnection(String id, {String? firmwareVersion, int? batteryPct}) =>
      (_db.update(_db.devices)..where((d) => d.id.equals(id))).write(
        DevicesCompanion(
          lastConnectedAt: Value(DateTime.now()),
          firmwareVersion: firmwareVersion == null ? const Value.absent() : Value(firmwareVersion),
          batteryPct: batteryPct == null ? const Value.absent() : Value(batteryPct.clamp(0, 100)),
        ),
      );

  Future<String?> readSecret(String id, String name) => _secrets.read(DeviceSecrets.key(id, name));
  Future<void> writeSecret(String id, String name, String value) => _secrets.write(DeviceSecrets.key(id, name), value);

  /// Deletes the record and every secret stored for it.
  Future<void> remove(String id) async {
    await _secrets.deleteWhere((k) => DeviceSecrets.belongsTo(k, id));
    await (_db.delete(_db.devices)..where((d) => d.id.equals(id))).go();
  }

  static String _cleanName(String n) {
    final s = n.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
    if (s.isEmpty) return 'Device';
    return s.length > 40 ? s.substring(0, 40) : s;
  }

  static RegisteredDevice _map(DeviceRow r) => RegisteredDevice(
    id: r.id,
    moduleId: r.moduleId,
    name: r.name,
    model: r.model,
    hardwareId: r.hardwareId,
    transport: DeviceTransport.values.asNameMap()[r.transport] ?? DeviceTransport.ble,
    ownership: Ownership.values.asNameMap()[r.ownership] ?? Ownership.local,
    createdAt: r.createdAt,
    firmwareVersion: r.firmwareVersion,
    lastConnectedAt: r.lastConnectedAt,
    batteryPct: r.batteryPct,
  );
}

final deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => DeviceRepository(ref.watch(appDatabaseProvider), ref.watch(secureStoreProvider)),
);

final devicesProvider = StreamProvider<List<RegisteredDevice>>((ref) => ref.watch(deviceRepositoryProvider).watchAll());

final deviceProvider = StreamProvider.family<RegisteredDevice?, String>((ref, id) => ref.watch(deviceRepositoryProvider).watch(id));
