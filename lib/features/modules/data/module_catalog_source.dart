import 'dart:convert';

import 'package:flutter/services.dart';

import '../../../core/logging/log.dart';
import '../../../core/security/integrity.dart';
import '../domain/module_manifest.dart';

/// Where manifests come from.
abstract interface class ModuleCatalogSource {
  /// Raw manifest objects. Verification happens in [ManifestVerifier], not in the source.
  Future<List<Map<String, Object?>>> load();

  /// True when manifests from this source must also carry a valid platform signature.
  bool get requiresSignature;
}

/// Manifests shipped inside the app bundle (`assets/modules/catalog.json`). They are as trusted as
/// the app binary itself, but are still checksum-verified so a corrupted or hand-edited catalog
/// can never activate a module with the wrong configuration.
///
/// A remote source (platform module-release API) is not implemented: no DevoArc platform backend
/// exists in the repository yet. When it does, it must set [requiresSignature] = true.
class BundledCatalogSource implements ModuleCatalogSource {
  const BundledCatalogSource([this.assetPath = 'assets/modules/catalog.json']);
  final String assetPath;

  @override
  bool get requiresSignature => false;

  @override
  Future<List<Map<String, Object?>>> load() async {
    final raw = jsonDecode(await rootBundle.loadString(assetPath));
    if (raw is! Map || raw['modules'] is! List) throw const FormatException('catalog.json: expected {"modules": [...]}');
    return [for (final m in raw['modules'] as List<Object?>) (m! as Map).cast<String, Object?>()];
  }
}

class ManifestRejection {
  const ManifestRejection(this.moduleId, this.reason);
  final String moduleId;
  final String reason;
}

class VerifiedCatalog {
  const VerifiedCatalog(this.manifests, this.rejected);
  final List<ModuleManifest> manifests;
  final List<ManifestRejection> rejected;
}

/// Checks checksum (always) and Ed25519 signature (when the source requires it) before parsing.
class ManifestVerifier {
  const ManifestVerifier({this.signingPublicKey = ''});
  final String signingPublicKey;

  Future<VerifiedCatalog> verify(List<Map<String, Object?>> raws, {required bool requireSignature}) async {
    final ok = <ModuleManifest>[];
    final rejected = <ManifestRejection>[];
    final seen = <String>{};
    for (final raw in raws) {
      final id = raw['moduleId'] is String ? raw['moduleId']! as String : '?';
      final declared = raw['checksum'];
      final signed = Map<String, Object?>.of(raw)..remove('signature');
      final actual = Integrity.jsonChecksum(signed);
      if (declared is! String || !Integrity.constantTimeEquals(declared, actual)) {
        rejected.add(ManifestRejection(id, 'checksum mismatch'));
        Log.e('modules', 'manifest $id rejected: checksum mismatch');
        continue;
      }
      if (requireSignature) {
        final sig = raw['signature'];
        final valid =
            signingPublicKey.isNotEmpty &&
            sig is String &&
            await Integrity.verifyEd25519(
              message: utf8.encode(Integrity.canonicalJson(signed)),
              signatureB64: sig,
              publicKeyB64: signingPublicKey,
            );
        if (!valid) {
          rejected.add(ManifestRejection(id, 'invalid signature'));
          continue;
        }
      }
      try {
        final m = ModuleManifest.fromJson(signed);
        if (!seen.add(m.moduleId)) {
          rejected.add(ManifestRejection(id, 'duplicate moduleId'));
          continue;
        }
        ok.add(m);
      } catch (e) {
        rejected.add(ManifestRejection(id, 'invalid manifest: $e'));
      }
    }
    return VerifiedCatalog(ok, rejected);
  }
}
