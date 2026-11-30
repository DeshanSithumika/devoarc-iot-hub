import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_database.dart';

enum EventKind { deviceConnected, deviceDisconnected, devicePaired, deviceRemoved, moduleInstalled, moduleRemoved, deviceAlert }

class AppEvent {
  const AppEvent({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    required this.read,
    this.deviceId,
  });
  final int id;
  final EventKind kind;
  final String title, body;
  final String? deviceId;
  final DateTime at;
  final bool read;
}

/// Local, persisted notification history. Push notifications (FCM) are not wired up yet: they
/// need the platform backend and Firebase project configuration (see docs/STATUS.md).
class EventLog {
  EventLog(this._db);
  final AppDatabase _db;

  static const maxEvents = 300;

  Future<void> add(EventKind kind, String title, {String body = '', String? deviceId}) async {
    await _db
        .into(_db.appEvents)
        .insert(AppEventsCompanion.insert(kind: kind.name, title: title, body: Value(body), deviceId: Value(deviceId), at: DateTime.now()));
    // Keep the table bounded.
    await _db.customStatement('DELETE FROM app_events WHERE id NOT IN (SELECT id FROM app_events ORDER BY id DESC LIMIT $maxEvents)');
  }

  Stream<List<AppEvent>> watch() => (_db.select(_db.appEvents)..orderBy([(e) => OrderingTerm.desc(e.id)])).watch().map(
    (rows) => rows
        .map(
          (r) => AppEvent(
            id: r.id,
            kind: EventKind.values.asNameMap()[r.kind] ?? EventKind.deviceAlert,
            title: r.title,
            body: r.body,
            deviceId: r.deviceId,
            at: r.at,
            read: r.read,
          ),
        )
        .toList(),
  );

  Future<void> markAllRead() => _db.update(_db.appEvents).write(const AppEventsCompanion(read: Value(true)));
  Future<void> clear() => _db.delete(_db.appEvents).go();
}

final eventLogProvider = Provider<EventLog>((ref) => EventLog(ref.watch(appDatabaseProvider)));
final eventsProvider = StreamProvider<List<AppEvent>>((ref) => ref.watch(eventLogProvider).watch());
final unreadCountProvider = Provider<int>((ref) => ref.watch(eventsProvider).value?.where((e) => !e.read).length ?? 0);
