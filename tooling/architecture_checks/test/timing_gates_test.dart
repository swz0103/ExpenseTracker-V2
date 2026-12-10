import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The timing gates judge wall-clock time on a shared runner, and were
/// the most frequent reason a pull request failed (audit TST-01): a gate
/// over its limit is run once more and fails only when over it twice in
/// a row, and what each measured is kept with the run, passed or not.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  String read(String path) =>
      File(p.joinAll([root, ...path.split('/')])).readAsStringSync();

  test('a timing gate is run once more, and only a timing gate', () {
    final config =
        loadYaml(read('apps/expense_tracker/dart_test.yaml')) as YamlMap;
    // Once, not more: a gate over its limit twice in a row is a slowdown.
    expect((config['tags'] as YamlMap)['timing'], {'retry': 1});
    // Anything else retried would hide a flaky test.
    expect(config.containsKey('retry'), isFalse);
    for (final MapEntry(:key, :value) in (config['tags'] as YamlMap).entries) {
      if (key == 'timing') continue;
      expect(
        value is YamlMap && value.containsKey('retry'),
        isFalse,
        reason: 'tag $key',
      );
    }
  });

  test('the host checks keep the timing output before judging it', () {
    final script = read('tooling/run-host-checks.ps1');
    final kept = script.indexOf(
      "Set-Content -Encoding utf8 'build/timing.txt'",
    );
    final judged = script.indexOf(r'if ($timingExit -ne 0)');
    expect(kept, isNot(-1));
    expect(judged, greaterThan(kept));
  });

  test('the integration workflow keeps the timing output, passed or not', () {
    final workflow = loadYaml(
      read('.github/workflows/integration-validation.yml'),
    ) as YamlMap;
    final steps = [
      for (final job in (workflow['jobs'] as YamlMap).values)
        for (final step in (job as YamlMap)['steps'] as YamlList)
          step as YamlMap,
    ];
    final keep = steps.where(
      (s) =>
          (s['with'] as YamlMap?)?['path'] ==
          'apps/expense_tracker/build/timing.txt',
    );
    expect(keep, hasLength(1));
    expect(keep.single['if'], 'always()');
    expect('${keep.single['uses']}', startsWith('actions/upload-artifact@'));
  });
}
