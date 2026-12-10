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
