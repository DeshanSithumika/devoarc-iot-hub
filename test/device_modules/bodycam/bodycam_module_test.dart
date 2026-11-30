import 'package:devoarc_iot_hub/core/device/device_link.dart';
import 'package:devoarc_iot_hub/core/storage/app_database.dart';
import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/data/connection_store.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/domain/camera_status.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/domain/pairing_info.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/presentation/bodycam_controller.dart';
import 'package:devoarc_iot_hub/device_modules/bodycam/presentation/screens/pairing_flow_screen.dart';
import 'package:devoarc_iot_hub/features/devices/data/device_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('BodyCam link states map to Core link status', () {
    expect(toLinkStatus(BodyCamLink.notConfigured), LinkStatus.notConfigured);
    expect(toLinkStatus(BodyCamLink.connecting), LinkStatus.connecting);
    expect(toLinkStatus(BodyCamLink.connected), LinkStatus.connected);
    expect(toLinkStatus(BodyCamLink.unreachable), LinkStatus.disconnected);
    expect(toLinkStatus(BodyCamLink.unauthorized), LinkStatus.unauthorized);
  });

  group('secrets', () {
    late AppDatabase db;
    late MemorySecureStore secure;
    late DeviceRepository repo;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      db = AppDatabase(NativeDatabase.memory());
      secure = MemorySecureStore();
      repo = DeviceRepository(db, secure);
    });
    tearDown(() => db.close());

    test('token and Wi-Fi password go to secure storage, never to SharedPreferences', () async {
      final store = BodyCamConnectionStore(repo);
      await store.save(
        'dev1',
        const DeviceConnection(
          host: '192.168.43.20',
          token: 'tok-secret',
          apSsid: 'DevoArc-BodyCam-7F3A',
          apPassword: 'wifi-secret',
          staIp: '192.168.43.20',
        ),
      );

      expect(secure.values[DeviceSecrets.key('dev1', 'token')], 'tok-secret');
      expect(secure.values[DeviceSecrets.key('dev1', 'apPassword')], 'wifi-secret');

      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getKeys().map((k) => '${prefs.get(k)}').join(' ');
      expect(stored, isNot(contains('tok-secret')));
      expect(stored, isNot(contains('wifi-secret')));
      expect(prefs.getKeys().every((k) => k.startsWith('bodycam.dev1.')), isTrue);

      final loaded = await store.load('dev1', apSsid: 'DevoArc-BodyCam-7F3A');
      expect(loaded.token, 'tok-secret');
      expect(loaded.apPassword, 'wifi-secret');
      expect(loaded.host, '192.168.43.20');

      await BodyCamConnectionStore.clear('dev1');
      expect(prefs.getKeys(), isEmpty);
    });

    test('pairing registers the camera with secrets in secure storage only', () async {
      const info = PairingInfo(id: '7F3A', ssid: 'DevoArc-BodyCam-7F3A', password: 'wifi-secret', token: 'tok-secret');
      final status = CameraStatus.fromJson(const {'version': '1.0.0', 'state': 'READY'});
      final paired = pairedDeviceFor(info, status);
      expect(paired.moduleId, 'devoarc.bodycam');
      expect(paired.hardwareId, 'DevoArc-BodyCam-7F3A');
      expect(paired.transport, DeviceTransport.wifiAccessPoint);
      expect(paired.firmwareVersion, '1.0.0');

      final d = await repo.register(paired);
      expect(await repo.readSecret(d.id, 'token'), 'tok-secret');
      expect(await repo.readSecret(d.id, 'apPassword'), 'wifi-secret');
      expect(d.name, 'BodyCam 7F3A');

      await repo.remove(d.id);
      expect(secure.values, isEmpty);
    });
  });
}
