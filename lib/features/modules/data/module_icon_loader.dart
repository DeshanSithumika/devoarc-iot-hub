import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/log.dart';
import '../../../core/security/integrity.dart';
import 'remote_catalog_source.dart';

/// Downloads module icons published next to the catalogue. An icon is used only when its SHA-256
/// equals the `iconSha256` in the (signed) manifest, so a replaced image on GitHub is rejected.
/// Verified icons are cached on disk by hash; content-addressed, so the cache never goes stale.
class ModuleIconLoader {
  ModuleIconLoader({required this.dio, required this.cacheDir});
  final Dio dio;
  final Future<Directory> Function() cacheDir;

  static const maxBytes = 512 * 1024;
  static final _hex = RegExp(r'^[0-9a-f]{64}$');

  Future<Uint8List?> load(String url, String sha256) async {
    final hash = sha256.toLowerCase().replaceFirst('sha256:', '');
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || !_hex.hasMatch(hash)) return null;
    final dir = Directory('${(await cacheDir()).path}/icons');
    final file = File('${dir.path}/$hash');
    try {
      if (file.existsSync()) {
        final b = await file.readAsBytes();
        if (Integrity.sha256Hex(b) == hash) return b;
        await file.delete();
      }
      final r = await dio.getUri<List<int>>(uri, options: Options(responseType: ResponseType.bytes));
      final bytes = Uint8List.fromList(r.data ?? const []);
      if (bytes.isEmpty || bytes.length > maxBytes) return null;
      if (!Integrity.constantTimeEquals(Integrity.sha256Hex(bytes), hash)) {
        Log.e('modules', 'icon hash mismatch for $url, ignored');
        return null;
      }
      if (!dir.existsSync()) dir.createSync(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      return bytes;
    } catch (e) {
      Log.d('modules', 'icon unavailable ($url): $e');
      return null;
    }
  }
}

final moduleIconLoaderProvider = Provider<ModuleIconLoader>(
  (ref) => ModuleIconLoader(dio: ref.watch(catalogDioProvider), cacheDir: ref.watch(catalogCacheDirProvider)),
);

/// Verified icon bytes for (url, sha256), or null → the UI shows the built-in glyph.
final moduleIconProvider = FutureProvider.family<Uint8List?, (String, String)>(
  (ref, key) => ref.watch(moduleIconLoaderProvider).load(key.$1, key.$2),
);
