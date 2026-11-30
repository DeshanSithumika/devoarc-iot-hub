// Seals the bundled module catalogue: adds a `checksum` to every manifest.
//   dart run tool/seal_manifests.dart          (write assets/modules/catalog.json)
//   dart run tool/seal_manifests.dart --check  (exit 1 if catalog.json is out of date; for CI)
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:devoarc_iot_hub/core/security/integrity.dart';

void main(List<String> args) {
  final src = File('assets/modules/catalog.source.json');
  final out = File('assets/modules/catalog.json');
  final json = (jsonDecode(src.readAsStringSync()) as Map).cast<String, Object?>();
  final modules = [
    for (final m in json['modules']! as List<Object?>)
      () {
        final map = Map<String, Object?>.of((m! as Map).cast<String, Object?>())..remove('checksum');
        map['checksum'] = Integrity.jsonChecksum(map);
        return map;
      }(),
  ];
  final sealed = const JsonEncoder.withIndent('  ').convert({'modules': modules});
  if (args.contains('--check')) {
    final ok = out.existsSync() && out.readAsStringSync().trim() == sealed.trim();
    print(ok ? 'catalog.json is up to date' : 'catalog.json is stale: run dart run tool/seal_manifests.dart');
    exit(ok ? 0 : 1);
  }
  out.writeAsStringSync('$sealed\n');
  for (final m in modules) {
    print('${m['moduleId']}  ${m['checksum']}');
  }
}
