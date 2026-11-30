import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/core/storage/app_database.dart';
import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:devoarc_iot_hub/features/devices/domain/registered_device.dart';
import 'package:devoarc_iot_hub/features/notifications/data/event_log.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late MemorySecureStore secure;
  late DeviceRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    secure = MemorySecureStore();
    repo = DeviceRepository(db, secure);
  });
  tearDown(() => db.close());

  const paired = PairedDevice(
    moduleId: 'devoarc.bodycam',
    name: 'BodyCam 7F3A',
    model: 'ESP32-CAM',
    hardwareId: 'DevoArc-BodyCam-7F3A',
    transport: DeviceTransport.wifiAccessPoint,
    firmwareVersion: '1.0.0',
    secrets: {'token': 't0k3n', 'apPassword': 'pa55word'},
  );

  test('registers a device with local ownership; secrets go to the secure store only', () async {
    final d = await repo.register(paired);
    expect(d.ownership, Ownership.local);
    expect(d.id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(await repo.readSecret(d.id, 'token'), 't0k3n');
    final row = await db.select(db.devices).getSingle();
    expect(row.toString(), isNot(contains('t0k3n')));
    expect(row.toString(), isNot(contains('pa55word')));
  });

  test('re-pairing the same hardware updates instead of duplicating, keeping the user\'s name', () async {
    final d1 = await repo.register(paired);
    await repo.rename(d1.id, 'Bike cam');
    final d2 = await repo.register(
      const PairedDevice(
        moduleId: 'devoarc.bodycam',
        name: 'BodyCam 7F3A',
        model: 'ESP32-CAM',
        hardwareId: 'DevoArc-BodyCam-7F3A',
        transport: DeviceTransport.wifiAccessPoint,
        firmwareVersion: '1.0.1',
      ),
    );
    expect(d2.id, d1.id);
    expect(d2.name, 'Bike cam');
    expect(d2.firmwareVersion, '1.0.1');
    expect(await db.select(db.devices).get(), hasLength(1));
  });

  test('names are sanitised', () async {
    final d = await repo.register(paired);
    await repo.rename(d.id, '  \u0000Garage\u0007  ');
    expect((await repo.get(d.id))!.name, 'Garage');
    await repo.rename(d.id, 'x' * 80);
    expect((await repo.get(d.id))!.name.length, 40);
  });

  test('recordConnection clamps battery and updates firmware', () async {
    final d = await repo.register(paired);
    await repo.recordConnection(d.id, firmwareVersion: '2.0.0', batteryPct: 140);
    final r = (await repo.get(d.id))!;
    expect(r.firmwareVersion, '2.0.0');
    expect(r.batteryPct, 100);
  });

  test('remove deletes the record and only that device\'s secrets', () async {
    final d = await repo.register(paired);
    final other = await repo.register(
      const PairedDevice(
        moduleId: 'devoarc.bodycam',
        name: 'Other',
        model: 'ESP32-CAM',
        hardwareId: 'other',
        transport: DeviceTransport.wifiAccessPoint,
        secrets: {'token': 'keep'},
      ),
    );
    await repo.remove(d.id);
    expect(await repo.get(d.id), isNull);
    expect(secure.values.keys.where((k) => k.contains(d.id)), isEmpty);
    expect(await repo.readSecret(other.id, 'token'), 'keep');
  });

  test('event log is bounded and supports mark-all-read', () async {
    final log = EventLog(db);
    for (var i = 0; i < EventLog.maxEvents + 5; i++) {
      await log.add(EventKind.deviceConnected, 'e$i');
    }
    var events = await log.watch().first;
    expect(events, hasLength(EventLog.maxEvents));
    expect(events.first.title, 'e${EventLog.maxEvents + 4}');
    await log.markAllRead();
    events = await log.watch().first;
    expect(events.every((e) => e.read), isTrue);
  });
}
