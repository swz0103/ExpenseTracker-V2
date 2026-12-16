/// The figures of the rules' debt that docs/roadmap.md's 現況 shows,
/// read from where the rules keep them rather than copied by hand
/// (ARC-04, ARC-06): the ratchet's baseline (`tooling/rules/baseline.json`)
/// and the registry of single sources (`tooling/rules/owners.yaml`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// What the baseline allows of [rule] in all, summed over its files; 0
/// for a rule it does not name.
int baselineTotal(String root, String rule) {
  final file = File(p.join(root, 'tooling', 'rules', 'baseline.json'));
  final baseline = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final counts = baseline[rule] as Map<String, Object?>? ?? const {};
  return counts.values.fold(0, (n, c) => n + (c! as int));
}

/// How many items of owners.yaml have each status, by status.
Map<String, int> ownerStatuses(String root) {
  final file = File(p.join(root, 'tooling', 'rules', 'owners.yaml'));
  final doc = loadYaml(file.readAsStringSync()) as YamlMap;
  final counts = <String, int>{};
  for (final item in (doc['items'] as YamlList).cast<YamlMap>()) {
    final status = item['status'] as String;
    counts[status] = (counts[status] ?? 0) + 1;
  }
  return counts;
}

/// The app's ledger (`lib/src/core/ledger`) as ADR-0012 measures it: its
/// Dart files, their lines, and how many import a Flutter library (only
/// `foundation.dart` is allowed, by layers_test).
({int files, int lines, int flutter}) ledgerFigures(String root) {
  final dir = Directory(
    p.join(root, 'apps', 'expense_tracker', 'lib', 'src', 'core', 'ledger'),
  );
  final flutterImport = RegExp(
    r'''^\s*(import|export)\s+['"]package:flutter/''',
    multiLine: true,
  );
  var files = 0, lines = 0, flutter = 0;
  for (final f in dir.listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    final text = f.readAsStringSync();
    files++;
    lines += const LineSplitter().convert(text).length;
    if (flutterImport.hasMatch(text)) flutter++;
  }
  return (files: files, lines: lines, flutter: flutter);
}
