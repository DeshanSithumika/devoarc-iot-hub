// Validates declarative module manifests before they are published.
//   dart run tool/check_module.dart ../devoarc-modules/modules/<id>/manifest.json [more…]
// Exit code 1 when any manifest's `runtime` section is invalid.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:devoarc_iot_hub/device_modules/declarative/spec/runtime_spec.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    print('usage: dart run tool/check_module.dart <manifest.json>…');
    exit(2);
  }
  var failed = false;
  for (final path in args) {
    try {
      final m = (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, Object?>();
      final id = m['moduleId'] ?? path;
      if (!RuntimeSpec.isDeclarative(m['runtime'])) {
        print('-  $id: no declarative runtime (needs module code in the app)');
        continue;
      }
      final s = RuntimeSpec.parse(m['runtime']);
      print(
        '✓  $id: ${s.state.length} state variables, ${s.outputs.length} output / ${s.inputs.length} input frame(s), '
        '${s.screen.length} screen widgets',
      );
    } on SpecException catch (e) {
      failed = true;
      print('✗  $path\n   $e');
    } on FormatException catch (e) {
      failed = true;
      print('✗  $path\n   not valid JSON: ${e.message}');
    }
  }
  exit(failed ? 1 : 0);
}
