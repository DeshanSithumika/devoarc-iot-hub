import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_client.dart';
import '../../../core/logging/log.dart';

/// Thrown when the remote catalogue cannot be used. The message is user-facing.
class CatalogFetchException implements Exception {
  CatalogFetchException(this.message, {this.offline = false});
  final String message;
  final bool offline;
  @override
  String toString() => message;
}

class RemoteCatalogResult {
  const RemoteCatalogResult({required this.modules, required this.fetchedAt, required this.fromCache, this.publishedAt});
  final List<Map<String, Object?>> modules;
  final DateTime fetchedAt;
  final DateTime? publishedAt;

  /// True when the server said "not modified" or the network failed and the last good copy was used.
  final bool fromCache;
}

/// Downloads the published module catalogue from any HTTPS URL: a GitHub repository
/// (raw.githubusercontent.com), a GitHub Release asset, or later the DevoArc platform API.
///
/// Every manifest in it must carry an Ed25519 signature made with the publisher's private key;
/// signatures are checked by [ManifestVerifier] (requireSignature: true), never here. This class
/// only transports and caches bytes.
///
/// Catalogue document:
/// ```json
/// {"schemaVersion": 1, "publishedAt": "2026-12-01T10:00:00Z", "modules": [ {…manifest, "checksum", "signature"} ]}
/// ```
class RemoteCatalogSource {
  RemoteCatalogSource({required this.url, required this.dio, required this.cacheDir});

  final Uri url;
  final Dio dio;
  final Future<Directory> Function() cacheDir;

  static const maxBytes = 1024 * 1024;
  static const supportedSchema = 1;

  Future<File> _cacheFile() async {
    final dir = await cacheDir();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/remote_catalog.json');
  }

  /// Last catalogue that was downloaded and parsed successfully, if any.
  Future<RemoteCatalogResult?> cached() async {
    try {
      final f = await _cacheFile();
      if (!f.existsSync()) return null;
      final c = jsonDecode(await f.readAsString()) as Map<String, Object?>;
      if (c['url'] != url.toString()) return null; // catalogue URL changed with an app update
      final parsed = _parse(c['body']! as String);
      return RemoteCatalogResult(
          modules: parsed.$1, publishedAt: parsed.$2, fetchedAt: DateTime.parse(c['fetchedAt']! as String), fromCache: true);
    } catch (e) {
      Log.e('catalog', 'cache unreadable, ignoring', e);
      return null;
    }
  }

  /// Fetches the catalogue (conditional GET with ETag). Falls back to the cache when offline.
  Future<RemoteCatalogResult> fetch() async {
    if (url.scheme != 'https') throw CatalogFetchException('Module catalogue must use HTTPS.');
    final f = await _cacheFile();
    Map<String, Object?>? cache;
    try {
      if (f.existsSync()) cache = jsonDecode(await f.readAsString()) as Map<String, Object?>;
      if (cache?['url'] != url.toString()) cache = null;
    } catch (_) {
      cache = null;
    }
    try {
      final r = await dio.getUri<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {if (cache?['etag'] is String) 'If-None-Match': cache!['etag'], 'Accept': 'application/json'},
          validateStatus: (s) => s == 200 || s == 304,
        ),
      );
      final now = DateTime.now();
      if (r.statusCode == 304 && cache != null) {
        final parsed = _parse(cache['body']! as String);
        await f.writeAsString(jsonEncode({...cache, 'fetchedAt': now.toUtc().toIso8601String()}));
        return RemoteCatalogResult(modules: parsed.$1, publishedAt: parsed.$2, fetchedAt: now, fromCache: true);
      }
      final bytes = r.data ?? const <int>[];
      if (bytes.length > maxBytes) throw CatalogFetchException('Module catalogue is too large.');
      final body = utf8.decode(bytes);
      final parsed = _parse(body); // throws on malformed content: never cache a bad document
      await f.writeAsString(jsonEncode({
        'url': url.toString(),
        'etag': r.headers.value('etag'),
        'fetchedAt': now.toUtc().toIso8601String(),
        'body': body,
      }));
      return RemoteCatalogResult(modules: parsed.$1, publishedAt: parsed.$2, fetchedAt: now, fromCache: false);
    } on DioException catch (e) {
      final offline = e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout;
      final code = e.response?.statusCode;
      throw CatalogFetchException(
        offline
            ? 'Offline. Showing modules from the last update.'
            : code == 404
                ? 'Module catalogue not found at the configured address.'
                : 'Could not update modules${code != null ? ' (HTTP $code)' : ''}.',
        offline: offline,
      );
    } on FormatException catch (e) {
      throw CatalogFetchException('The published module catalogue is invalid: ${e.message}');
    }
  }

  static (List<Map<String, Object?>>, DateTime?) _parse(String body) {
    final Object? doc;
    try {
      doc = jsonDecode(body);
    } catch (_) {
      throw const FormatException('not JSON');
    }
    if (doc is! Map) throw const FormatException('expected an object');
    if (doc['schemaVersion'] != supportedSchema) {
      throw FormatException('unsupported schemaVersion ${doc['schemaVersion']} (this app reads $supportedSchema)');
    }
    final mods = doc['modules'];
    if (mods is! List) throw const FormatException('missing "modules" list');
    final list = <Map<String, Object?>>[];
    for (final m in mods) {
      if (m is! Map) throw const FormatException('module entry is not an object');
      list.add(m.cast<String, Object?>());
    }
    final published = doc['publishedAt'] is String ? DateTime.tryParse(doc['publishedAt']! as String) : null;
    return (list, published);
  }
}

/// Separate Dio for public catalogue downloads: no DevoArc auth headers are ever sent to GitHub.
final catalogDioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 20)));
  ref.onDispose(dio.close);
  return dio;
});

final catalogCacheDirProvider = Provider<Future<Directory> Function()>(
  (ref) => () async => Directory('${(await getApplicationSupportDirectory()).path}/module_catalog'),
);

/// Null when no remote catalogue is configured (bundled modules only).
final remoteCatalogSourceProvider = Provider<RemoteCatalogSource?>((ref) {
  final cfg = ref.watch(appConfigProvider);
  if (cfg.modulesUrl.isEmpty) return null;
  final uri = Uri.tryParse(cfg.modulesUrl);
  if (uri == null) return null;
  return RemoteCatalogSource(url: uri, dio: ref.watch(catalogDioProvider), cacheDir: ref.watch(catalogCacheDirProvider));
});
