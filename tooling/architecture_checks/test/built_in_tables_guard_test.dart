/// The guard that has the tables written into the app looked at again.
///
/// It reads the REAL date on purpose: run every night, it fails from the
/// day a table names as its next check. Hold the table against the source
/// its file names, put right what changed, and move both days. Which tables
/// there are, and how the days are read, is tested in
/// built_in_tables_test.dart.
@Tags(['calendar'])
library;

import 'dart:io';

import 'package:architecture_checks/built_in_tables.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('no table written into the app is due to be checked', () {
    final root = p.normalize(p.join(Directory.current.path, '..', '..'));
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    expect(
      [
        for (final table in builtInTables(root))
          if (table.dueOn(today)) '$table',
      ],
      isEmpty,
      reason:
          'Hold each against the source its file names, then move its '
          '"Last checked" and "Next check".',
    );
  });
}
