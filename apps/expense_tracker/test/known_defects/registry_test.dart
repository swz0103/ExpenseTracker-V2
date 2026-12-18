// Keeps STATUS.md and the skipped tests of this folder in step: every
// skipped id is listed there with its package and file, and none is
// recorded as a test that passes when enabled (such a test would not
// detect its defect). While no defect is open nothing in the folder is
// skipped, so the check is also run on a sample defect, to show it still
// finds what it is for.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'known_defect.dart';

/// One row of the table in STATUS.md.
typedef Row = ({String id, String package, String file, String fails});

final _mark = RegExp(r"knownDefect\('([^']+)',\s*'([^']+)'\)");

/// The ids marked in [sources] (a test file's name and its text), with
/// their package and file.
Map<String, (String, String)> marksIn(Map<String, String> sources) => {
  for (final MapEntry(key: name, value: text) in sources.entries)
    for (final m in _mark.allMatches(text)) m[1]!: (m[2]!, name),
};

/// The rows of the table in [lines] of STATUS.md.
List<Row> rowsOf(List<String> lines) => [
  for (final line in lines)
    if (line.startsWith('|'))
      if ([for (final c in line.split('|').skip(1)) c.trim()] case [
        final id,
        final package,
        final file,
        final fails,
        ...,
      ])
        // Header and separator rows have no id of the form ABC-12 or F12.
        if (RegExp(r'^([A-Z]{2,4}-\d+|F\d+)$').hasMatch(id))
          (id: id, package: package, file: file, fails: fails),
];

/// What is wrong between the marks and the rows: a mark not listed or
/// listed with another package or file, a row with no mark, and a row
/// that says its test passes when enabled.
List<String> faultsOf(Map<String, (String, String)> marks, List<Row> rows) {
  final listed = {for (final r in rows) r.id: r};
  return [
    for (final MapEntry(key: id, value: (package, file)) in marks.entries)
      if (listed[id] case final row?)
        if (row.package != package || row.file != file)
          '$id: STATUS.md says ${row.package} ${row.file}, '
              'the test says $package $file'
        else
          ...[]
      else
        '$id is not in STATUS.md',
    for (final r in rows)
      if (!marks.containsKey(r.id)) '${r.id} has no skipped test',
    for (final r in rows)
      if (r.fails != 'yes') '${r.id}: fails-when-enabled is "${r.fails}"',
  ];
}

void main() {
  const folder = 'test/known_defects';

  test('the folder\'s skipped known defects and STATUS.md agree', () {
    final sources = {
      for (final file in Directory(folder).listSync())
        if (file is File)
          if (file.uri.pathSegments.last case final name
              when name.endsWith('_test.dart') && name != 'registry_test.dart')
            name: file.readAsStringSync(),
    };
    final faults = faultsOf(
      marksIn(sources),
      rowsOf(File('$folder/STATUS.md').readAsLinesSync()),
    );
    expect(faults, isEmpty, reason: faults.join('\n'));
  });

  group('the check, on a sample defect', () {
    const sample = {
      'p9_9_sample_test.dart':
          "test('x', () {}, skip: knownDefect('LOG-99', '9.9'));",
    };
    const header = [
      '| id | package | test file | fails-when-enabled | note |',
      '|---|---|---|---|---|',
    ];

    test('a defect skipped is skipped, saying its id and package, unless '
        'RUN_KNOWN_DEFECTS asks for it to run', () {
      const enabled =
          bool.fromEnvironment('RUN_KNOWN_DEFECTS') ||
          String.fromEnvironment('RUN_KNOWN_DEFECTS') == '1';
      expect(
        knownDefect('LOG-99', '9.9'),
        enabled ? isNull : 'LOG-99 待工作包 9.9 修正',
      );
    });

    test('a skipped defect not listed is found, and so is a row with no '
        'test', () {
      expect(marksIn(sample), {'LOG-99': ('9.9', 'p9_9_sample_test.dart')});
      expect(faultsOf(marksIn(sample), rowsOf(header)), [
        'LOG-99 is not in STATUS.md',
      ]);
      expect(
        faultsOf(const {}, rowsOf([...header, '| LOG-99 | 9.9 | a | yes | |'])),
        ['LOG-99 has no skipped test'],
      );
    });

    test('listed with its package and file it passes; listed otherwise, or '
        'as passing when enabled, it is found', () {
      List<String> listedAs(String row) =>
          faultsOf(marksIn(sample), rowsOf([...header, row]));
      expect(listedAs('| LOG-99 | 9.9 | p9_9_sample_test.dart | yes | |'), []);
      expect(listedAs('| LOG-99 | 9.8 | p9_9_sample_test.dart | yes | |'), [
        'LOG-99: STATUS.md says 9.8 p9_9_sample_test.dart, '
            'the test says 9.9 p9_9_sample_test.dart',
      ]);
      expect(listedAs('| LOG-99 | 9.9 | p9_8_sample_test.dart | yes | |'), [
        'LOG-99: STATUS.md says 9.9 p9_8_sample_test.dart, '
            'the test says 9.9 p9_9_sample_test.dart',
      ]);
      expect(listedAs('| LOG-99 | 9.9 | p9_9_sample_test.dart | no | |'), [
        'LOG-99: fails-when-enabled is "no"',
      ]);
    });
  });
}
