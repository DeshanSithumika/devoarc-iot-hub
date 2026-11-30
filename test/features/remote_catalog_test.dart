import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:devoarc_iot_hub/app/configuration/app_config.dart';
import 'package:devoarc_iot_hub/core/api/api_client.dart';
import 'package:devoarc_iot_hub/core/security/integrity.dart';
import 'package:devoarc_iot_hub/core/storage/app_database.dart';
import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:devoarc_iot_hub/device_modules/registry.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_catalog_source.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_icon_loader.dart';
import 'package:devoarc_iot_hub/features/modules/data/module_repository.dart';
import 'package:devoarc_iot_hub/features/modules/data/remote_catalog_source.dart';
import 'package:devoarc_iot_hub/features/modules/domain/module_manifest.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'modules_test.dart' show FakeModule, FakeSource, manifest;

/// Serves canned responses; records request headers.
class FakeServer implements HttpClientAdapter {
  int status = 200;
  List<int> body = const [];
  String? etag;
  bool offline = false;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? b, Future<void>? cancel) async {
    requests.add(o);
    if (offline) throw DioException.connectionError(requestOptions: o, reason: 'offline');
    if (etag != null && o.headers['If-None-Match'] == etag) return ResponseBody.fromBytes(const [], 304);
    return ResponseBody.fromBytes(body, status, headers: {
      if (etag != null) 'etag': [etag!],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<(SimpleKeyPair, String)> newKey() async {
  final kp = await Ed25519().newKeyPair();
  return (kp, base64Encode((await kp.extractPublicKey()).bytes));
}

/// Signs like devoarc-modules/bin/publish.dart.
Future<Map<String, Object?>> signed(Map<String, Object?> m, SimpleKeyPair kp) async {
  final c = Map<String, Object?>.of(m)
    ..remove('checksum')
    ..remove('signature');
  c['checksum'] = Integrity.jsonChecksum(c);
  final sig = await Ed25519().sign(utf8.encode(Integrity.canonicalJson(c)), keyPair: kp);
  return {...c, 'signature': base64Encode(sig.bytes)};
}

List<int> doc(List<Map<String, Object?>> modules, {int schema = 1}) =>
    utf8.encode(jsonEncode({'schemaVersion': schema, 'publishedAt': '2026-12-01T10:00:00Z', 'modules': modules}));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late FakeServer server;
  late Dio dio;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('catalog_test');
    server = FakeServer();
    dio = Dio()..httpClientAdapter = server;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  RemoteCatalogSource source([String url = 'https://raw.githubusercontent.com/o/devoarc-modules/main/catalog.json']) =>
      RemoteCatalogSource(url: Uri.parse(url), dio: dio, cacheDir: () async => tmp);

  group('Publisher interop', () {
    test('catalog.json produced by devoarc-modules/bin/publish.dart verifies in the app', () async {
      final raw = jsonDecode(File('test/fixtures/github_catalog.json').readAsStringSync()) as Map<String, Object?>;
      final pub = File('test/fixtures/github_public_key.txt').readAsStringSync().trim();
      final mods = [for (final m in raw['modules']! as List<Object?>) (m! as Map).cast<String, Object?>()];
      final v = await ManifestVerifier(signingPublicKey: pub).verify(mods, requireSignature: true);
      expect(v.rejected, isEmpty);
      expect(v.manifests.map((m) => m.moduleId), containsAll(['devoarc.orbitdrive', 'devoarc.bodycam']));
      final cam = v.manifests.firstWhere((m) => m.moduleId == 'devoarc.bodycam');
      expect(cam.iconSha256, Integrity.sha256Hex(File('test/fixtures/bodycam_icon.png').readAsBytesSync()));

      final (_, otherKey) = await newKey();
      final wrong = await ManifestVerifier(signingPublicKey: otherKey).verify(mods, requireSignature: true);
      expect(wrong.manifests, isEmpty, reason: 'a different publisher key must reject everything');
    });
  });

  group('RemoteCatalogSource', () {
    test('downloads, caches, and uses ETag (304) on the next fetch', () async {
      server.body = doc([manifest('a')]);
      server.etag = '"v1"';
      final s = source();
      final first = await s.fetch();
      expect(first.fromCache, isFalse);
      expect(first.modules.single['moduleId'], 'a');
      final second = await s.fetch();
      expect(second.fromCache, isTrue);
      expect(server.requests.last.headers['If-None-Match'], '"v1"');
      expect((await s.cached())!.modules.single['moduleId'], 'a');
    });

    test('offline falls back to the cache with an offline error', () async {
      server.body = doc([manifest('a')]);
      await source().fetch();
      server.offline = true;
      await expectLater(source().fetch(), throwsA(isA<CatalogFetchException>().having((e) => e.offline, 'offline', isTrue)));
      expect(await source().cached(), isNotNull);
    });

    test('rejects HTTP, wrong schema, malformed JSON and oversize documents; never caches them', () async {
      await expectLater(source('http://example.com/c.json').fetch(), throwsA(isA<CatalogFetchException>()));
      server.body = doc([manifest('a')], schema: 2);
      await expectLater(source().fetch(), throwsA(isA<CatalogFetchException>()));
      server.body = utf8.encode('<html>');
      await expectLater(source().fetch(), throwsA(isA<CatalogFetchException>()));
      server.body = List.filled(RemoteCatalogSource.maxBytes + 1, 32);
      await expectLater(source().fetch(), throwsA(isA<CatalogFetchException>()));
      expect(await source().cached(), isNull);
    });

    test('404 gives a clear message', () async {
      server.status = 404;
      await expectLater(source().fetch(), throwsA(isA<CatalogFetchException>().having((e) => e.message, 'm', contains('not found'))));
    });

    test('cache from a different catalogue URL is ignored', () async {
      server.body = doc([manifest('a')]);
      await source().fetch();
      expect(await source('https://example.com/other.json').cached(), isNull);
    });
  });

  group('Catalogue merge (bundled + GitHub)', () {
    late AppDatabase db;
    late ProviderContainer c;

    ProviderContainer make({required String pub, String modulesUrl = 'https://raw.githubusercontent.com/o/r/main/catalog.json'}) {
      db = AppDatabase(NativeDatabase.memory());
      return ProviderContainer(overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secureStoreProvider.overrideWithValue(MemorySecureStore()),
        moduleCatalogSourceProvider.overrideWithValue(FakeSource([manifest('a'), manifest('b')])),
        platformNameProvider.overrideWithValue('android'),
        moduleImplementationsProvider.overrideWithValue({'a': FakeModule('a'), 'b': FakeModule('b')}),
        catalogDioProvider.overrideWithValue(dio),
        catalogCacheDirProvider.overrideWithValue(() async => tmp),
        appConfigProvider.overrideWithValue(
            AppConfig(environment: 'development', apiBaseUrl: '', coreVersion: '1.0.0', manifestSigningKey: pub, modulesUrl: modulesUrl)),
      ]);
    }

    tearDown(() async {
      c.dispose();
      await db.close();
    });

    ModuleEntry entry(ProviderContainer c, String id) => c.read(moduleCatalogProvider).value!.firstWhere((e) => e.manifest.moduleId == id);

    test('a newer signed GitHub manifest wins and shows as an update; tampered/unsigned ones are dropped', () async {
      final (kp, pub) = await newKey();
      final tampered = {...await signed(manifest('b', version: '2.0.0'), kp), 'version': '3.0.0'};
      final unsigned = manifest('c');
      server.body = doc([await signed(manifest('a', version: '1.1.0'), kp), tampered, unsigned]);
      c = make(pub: pub);
      await c.read(moduleCatalogProvider.future);
      await c.read(moduleCatalogProvider.notifier).install('a');
      await c.read(moduleCatalogProvider.notifier).refreshRemote();

      expect(entry(c, 'a').manifest.version, '1.1.0');
      expect(entry(c, 'a').origin, ModuleOrigin.remote);
      expect(entry(c, 'a').state, ModuleInstallState.updateAvailable);
      expect(entry(c, 'b').manifest.version, '1.0.0', reason: 'tampered remote ignored, bundled kept');
      expect(entry(c, 'b').origin, ModuleOrigin.bundled);
      expect(c.read(moduleCatalogProvider).value!.any((e) => e.manifest.moduleId == 'c'), isFalse);
      final sync = c.read(catalogSyncProvider);
      expect(sync.status, CatalogSyncStatus.upToDate);
      expect(sync.rejected, 2);
      expect(sync.lastSynced, isNotNull);
    });

    test('older remote manifest never replaces the bundled one', () async {
      final (kp, pub) = await newKey();
      server.body = doc([await signed(manifest('a', version: '0.9.0'), kp)]);
      c = make(pub: pub);
      await c.read(moduleCatalogProvider.future);
      await c.read(moduleCatalogProvider.notifier).refreshRemote();
      expect(entry(c, 'a').manifest.version, '1.0.0');
    });

    test('fails closed without a signing key', () async {
      c = make(pub: '');
      await c.read(moduleCatalogProvider.future);
      await c.read(moduleCatalogProvider.notifier).refreshRemote();
      expect(c.read(catalogSyncProvider).status, CatalogSyncStatus.error);
      expect(server.requests, isEmpty);
    });

    test('remote modules survive a restart offline (cache re-verified)', () async {
      final (kp, pub) = await newKey();
      server.body = doc([await signed(manifest('a', version: '1.2.0'), kp)]);
      c = make(pub: pub);
      await c.read(moduleCatalogProvider.future);
      await c.read(moduleCatalogProvider.notifier).refreshRemote();
      c.dispose();
      await db.close();

      server.offline = true;
      c = make(pub: pub);
      await c.read(moduleCatalogProvider.future);
      expect(entry(c, 'a').manifest.version, '1.2.0');
      await c.read(moduleCatalogProvider.notifier).refreshRemote();
      expect(c.read(catalogSyncProvider).status, CatalogSyncStatus.offline);
    });

    test('disabled when no catalogue URL is configured', () async {
      c = make(pub: '', modulesUrl: '');
      await c.read(moduleCatalogProvider.future);
      expect(c.read(catalogSyncProvider).status, CatalogSyncStatus.disabled);
    });
  });

  group('Module icons', () {
    test('shown only when the bytes match the signed hash; cached by hash', () async {
      final png = File('test/fixtures/bodycam_icon.png').readAsBytesSync();
      final hash = Integrity.sha256Hex(png);
      server.body = png;
      final loader = ModuleIconLoader(dio: dio, cacheDir: () async => tmp);
      expect(await loader.load('https://x/icon.png', hash), png);
      server.offline = true;
      expect(await loader.load('https://x/icon.png', hash), png, reason: 'served from cache');
      server.offline = false;
      expect(await loader.load('https://x/other.png', 'a' * 64), isNull, reason: 'hash mismatch');
      expect(await loader.load('http://x/icon.png', hash), isNull, reason: 'HTTP never allowed, even when cached');
    });
  });

  test('bundled catalogue still parses with the new optional fields', () {
    final m = ModuleManifest.fromJson({...manifest('z'), 'accentColor': '#1CC6B4', 'publisher': 'DevoArc'});
    expect(m.accentColor, '#1CC6B4');
    expect(m.iconUrl, isNull);
  });
}
