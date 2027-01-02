import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The timing gates judge wall-clock time on a shared runner, and were
/// the most frequent reason a pull request failed: a gate
/// over its limit is run once more and fails only when over it twice in
/// a row, and what each measured is kept with the run, passed or not.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  String read(String path) =>
      File(p.joinAll([root, ...path.split('/')])).readAsStringSync();

  // `retry: 1` on the timing tag ran the whole test again, so a
  // gate's parity or integrity check that failed once passed the second
  // time. Only the measurement is taken again now (timing_gate.dart).
  test('no test is run again: only a timing gate\'s measurement', () {
    final app = p.join(root, 'apps', 'expense_tracker');
    final faults = retried(read('apps/expense_tracker/dart_test.yaml'), {
      for (final f
          in Directory(p.join(app, 'test'))
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')))
        p.relative(f.path, from: app): f.readAsStringSync(),
    });
    expect(faults, isEmpty);
  });

  test('the check finds a test run again whole, by its tag or its own '
      'retry, and a gate judged outside timingGate', () {
    const gate = '''
@Tags(['timing'])
library;
void main() {
  test('gate', () async {
    expect(book.parity, isA<InParity>());
    await timingGate('gate', () => shareOf(apart: a, whole: w, limit: 1));
  });
}
''';
    expect(retried('tags:\n  timing:\n  io:\n', {'test/perf/g.dart': gate}), [
      'test/support/timing_gate.dart: missing',
    ]);
    const support = {
      'test/support/timing_gate.dart': 'Future<void> timingGate() async {}\n',
    };
    expect(
      retried('tags:\n  timing:\n', {'test/perf/g.dart': gate, ...support}),
      isEmpty,
    );
    expect(retried('tags:\n  timing:\n    retry: 1\n', support), [
      'dart_test.yaml: tag timing has retry',
    ]);
    expect(retried('retry: 2\n', support), ['dart_test.yaml: retry']);
    expect(
      retried('tags:\n  timing:\n', {
        'test/a_test.dart': "test('x', () {}, retry: 1);",
        ...support,
      }),
      ['test/a_test.dart: retry'],
    );
    expect(
      retried('tags:\n  timing:\n', {
        'test/perf/g.dart': gate.replaceAll('timingGate', 'expectShare'),
        ...support,
      }),
      [
        'test/perf/g.dart: a timing file judged outside timingGate',
        'test/perf/g.dart: calls expectShare, not timingGate',
      ],
    );
    expect(
      retried('tags:\n  timing:\n', {
        'test/support/timing_gate.dart': 'Future<void> timingGate() async {\n  try {} on Object catch (_) {}\n}\n',
      }),
      ['test/support/timing_gate.dart: catches a failure'],
    );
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

  // `--tags timing` alone loaded every test file one at a time to find
  // the 24 gates, longer than they take. Only files holding the tag's word
  // are handed over, so a tag written another way would never run.
  test('the host checks hand over the timing files alone, and every one', () {
    expect(
      read('tooling/run-host-checks.ps1'),
      contains(
        'Select-String -LiteralPath \$_ -Pattern "\'timing\'" '
        '-SimpleMatch -Quiet',
      ),
    );
    final tests = Directory(p.join(root, 'apps', 'expense_tracker', 'test'));
    var found = 0;
    for (final file in tests.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('_test.dart')) continue;
      final text = file.readAsStringSync();
      if (text.contains("'timing'")) found++;
      expect(text, isNot(contains('"timing"')), reason: file.path);
      for (final tags in RegExp(r'@Tags\(([^)]*)\)').allMatches(text)) {
        // A constant's name in place of the word would hide the tag.
        expect(tags[1], matches(RegExp(r"^\[('\w+'(, )?)+\]$")));
      }
    }
    expect(found, greaterThan(0));
  });

  // A gate the host is too busy to judge is skipped, not passed: under
  // CI the host checks fail on it, and elsewhere they name how many were
  // skipped, by the words held.dart writes.
  test('the host checks fail an unjudged timing gate under CI and count '
      'the skipped ones elsewhere', () {
    final script = read('tooling/run-host-checks.ps1');
    final held = read('apps/expense_tracker/test/support/held.dart');
    final marker = RegExp(r"\$_ -match '([^']+)'")
        .allMatches(script)
        .map((m) => m.group(1)!);
    expect(marker, contains('INCONCLUSIVE: host contended'));
    expect(held, contains("'INCONCLUSIVE: host contended ("));
    final summary = script.substring(
      script.indexOf(r'if ($inconclusive.Count -gt 0) {'),
    );
    final failsUnderCi = summary.indexOf(r'if ($env:CI) {');
    expect(failsUnderCi, isNot(-1));
    expect(summary.indexOf('throw', failsUnderCi), greaterThan(failsUnderCi));
    expect(
      summary.indexOf('throw', failsUnderCi),
      lessThan(summary.indexOf('Write-Warning')),
    );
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

  // `--tags memory` without a file loaded and compiled
  // every test file of the app (about 19 minutes of a 40-minute job).
  // The memory peak gate runs too, after the heap gate,
  // in a run of its own.
  test('the host checks run the heap gate, then the memory peak gate, '
      'each by its file alone', () {
    final script = read('tooling/run-host-checks.ps1');
    final gates = RegExp(r'\$memoryGates = @\(([^)]*)\)')
        .firstMatch(script)
        ?.group(1);
    expect(
      gates,
      "'test/perf/heap_gate_test.dart', "
      "'test/perf/memory_peak_gate_test.dart'",
    );
    final arguments = RegExp(r'\$memoryArguments = @\(([^)]*)\)')
        .firstMatch(script)
        ?.group(1);
    expect(arguments, contains(r'$gate'));
    expect(arguments, contains("'--enable-vmservice'"));
    expect(arguments, isNot(contains('--tags')));
    expect(script, contains(r'foreach ($gate in $memoryGates)'));
    expect(script, isNot(contains("'--tags', 'memory'")));
    final kept = script.indexOf(
      "Set-Content -Encoding utf8 'build/memory.txt'",
    );
    expect(kept, isNot(-1));
    expect(
      script.indexOf(r'if ($memoryFailed.Count -gt 0)'),
      greaterThan(kept),
    );
  });

  test(
    'the integration workflow keeps the heap gate output, passed or not',
    () {
      final workflow = loadYaml(
        read('.github/workflows/integration-validation.yml'),
      ) as YamlMap;
      final keep = [
        for (final job in (workflow['jobs'] as YamlMap).values)
          for (final step in (job as YamlMap)['steps'] as YamlList)
            if ((step as YamlMap)['with'] case final YamlMap w
                when w['path'] == 'apps/expense_tracker/build/memory.txt')
              step,
      ];
      expect(keep, hasLength(1));
      expect(keep.single['if'], 'always()');
      expect('${keep.single['uses']}', startsWith('actions/upload-artifact@'));
    },
  );
}

/// What would run a test of the app again whole, a check that it is
/// right with it, from its test [config] (dart_test.yaml) and
/// its test [files] by path: a `retry` at the top or on a tag, a test's
/// own `retry:`; a timing file (tagged `timing`) that judges its timing
/// other than through `timingGate`, the one place that measures again,
/// and only the measurement; and a `timingGate` that catches a failure,
/// which would let a failed check be measured past.
List<String> retried(String config, Map<String, String> files) {
  final faults = <String>[];
  final yaml = loadYaml(config);
  if (yaml is YamlMap) {
    if (yaml.containsKey('retry')) faults.add('dart_test.yaml: retry');
    if (yaml['tags'] case final YamlMap tags) {
      for (final MapEntry(:key, :value) in tags.entries) {
        if (value is YamlMap && value.containsKey('retry')) {
          faults.add('dart_test.yaml: tag $key has retry');
        }
      }
    }
  }
  const gatePath = 'test/support/timing_gate.dart';
  switch (files[gatePath]) {
    case null:
      faults.add('$gatePath: missing');
    case final gate when RegExp(r'\bcatch\b|\bon \w+ *\{').hasMatch(gate):
      faults.add('$gatePath: catches a failure');
  }
  final timingTag = RegExp(
    r"""@Tags\(\[[^\]]*'timing'|tags: *(\[[^\]]*)?'timing'""",
  );
  for (final path in files.keys.toList()..sort()) {
    final text = files[path]!;
    if (RegExp(r'\bretry *: *\d').hasMatch(text)) faults.add('$path: retry');
    if (!timingTag.hasMatch(text)) continue;
    if (!text.contains('timingGate(')) {
      faults.add('$path: a timing file judged outside timingGate');
    }
    if (text.contains('expectShare(')) {
      faults.add('$path: calls expectShare, not timingGate');
    }
  }
  return faults;
}
