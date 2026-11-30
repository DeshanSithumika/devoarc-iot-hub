import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'app_database.g.dart';

/// Devices registered in this app. Holds no secrets (those live in SecureStore).
@DataClassName('DeviceRow')
class Devices extends Table {
  TextColumn get id => text()();
  TextColumn get moduleId => text()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  TextColumn get model => text()();

  /// Transport-level identity: BLE device id, camera SSID, … Not proof of ownership.
  TextColumn get hardwareId => text()();
  TextColumn get transport => text()();
  TextColumn get firmwareVersion => text().nullable()();

  /// local | pending | verified. `local` = registered on this phone only (no cloud account).
  TextColumn get ownership => text().withDefault(const Constant('local'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get lastConnectedAt => dateTime().nullable()();
  IntColumn get batteryPct => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('InstalledModuleRow')
class InstalledModules extends Table {
  TextColumn get moduleId => text()();
  TextColumn get version => text()();

  /// Canonical checksum of the manifest that was installed.
  TextColumn get checksum => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get installedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {moduleId};
}

/// Local notification/event history (device connected/disconnected, module updates…).
@DataClassName('AppEventRow')
class AppEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()();
  TextColumn get title => text()();
  TextColumn get body => text().withDefault(const Constant(''))();
  TextColumn get deviceId => text().nullable()();
  DateTimeColumn get at => dateTime()();
  BoolColumn get read => boolean().withDefault(const Constant(false))();
}

@DriftDatabase(tables: [Devices, InstalledModules, AppEvents])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'devoarc_iot_hub'));

  @override
  int get schemaVersion => 1;
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
