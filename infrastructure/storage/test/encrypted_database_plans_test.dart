// Review 152 R152-4: every statement the store writes out in
// encrypted_database.dart (EncryptedDatabase, ApartStore, RowWriter) keeps
// the plan the query planner gives it today. The statements are read from
// the source itself, so one added or changed is asked about without a
// list to keep. A plan that changes fails here against the snapshot
// (encrypted_database_plans.txt; `UPDATE_PLANS=1 dart test` writes it
// again, to be read before it is committed), and a read of the whole
// records table fails whatever the snapshot says, but where a statement
// means to read every record ([_wholeOnPurpose]). R152-1's two scans as a
// book opened were kept only by comments; this is what would have caught
// them. No time is measured: the same on any machine.
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:storage/src/journal_store.dart' show createJournalTables;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

import 'support/sql_literals.dart';
import 'support/whole_reads.dart';

/// The records table: it grows with the book.
const _large = ['rows'];

/// The statements that read every record on purpose, and why.
const _wholeOnPurpose = {
  'SELECT * FROM rows ORDER BY seq':
      'every record: the snapshot a backup reads, and rows() of no shelf',
  'SELECT count(*) AS n FROM rows': 'how many records there are (count)',
};

/// The records table [plan] reads whole where [sql] does not mean to.
Set<String> _unmeant(String sql, String plan) =>
    _wholeOnPurpose.containsKey(sql)
    ? const {}
    : wholeReads(sql, plan, large: _large);

final _source = File('lib/src/encrypted_database.dart').readAsStringSync();

/// A database of the store's own tables, made by the statements that
/// make them in the store ([createStatements]) and the journal's.
Database _schema() {
  final db = sqlite3.openInMemory();
  for (final create in createStatements(_source)) {
    db.execute(create);
  }
  createJournalTables(db);
  return db;
}

String _plan(Database db, String sql) {
  final explain = 'EXPLAIN QUERY PLAN $sql';
  final holes = db.prepare(explain);
  final count = holes.parameterCount;
  holes.close();
  return [
    for (final r in db.select(explain, List<Object?>.filled(count, null)))
      r['detail'] as String,
  ].join(' | ');
}

void main() {
  test('every statement of the store keeps its plan, and none reads the '
      'records whole but those that mean to', () {
    final db = _schema();
    addTearDown(db.close);
    final statements = sqlStatements(_source).toSet();
    // The source is read as it is meant to be: the statements kept as
    // constants and built by a function are among those found.
    for (final sql in [
      rowsButQuery,
      firstPlaceQuery,
      lastPlaceQuery,
      keptShelfQuery,
      keptPagedQuery(1),
      ..._wholeOnPurpose.keys,
    ]) {
      expect(statements, contains(sql));
    }
    expect(statements.length, greaterThan(20));

    final plans = {for (final sql in statements) sql: _plan(db, sql)};
    for (final MapEntry(key: sql, value: plan) in plans.entries) {
      final whole = _unmeant(sql, plan);
      expect(whole, isEmpty, reason: '$sql\n    reads ${whole.join()}: $plan');
    }
    // What a book's opening reads before it decodes a row (R152-1):
    // ranges of the shelf index, and each end of the order kept.
    expect(plans[rowsButQuery], startsWith('MULTI-INDEX OR'));
    expect(plans[firstPlaceQuery], 'SEARCH rows');
    expect(plans[lastPlaceQuery], 'SEARCH rows');

    final written = [
      for (final sql in plans.keys.toList()..sort())
        '$sql\n    => ${plans[sql]}'
            '${_wholeOnPurpose[sql] == null ? '' : '\n    (whole on purpose: ${_wholeOnPurpose[sql]})'}',
    ].join('\n');
    final snapshot = File('test/encrypted_database_plans.txt');
    if (Platform.environment['UPDATE_PLANS'] != null) {
      snapshot.writeAsStringSync('$written\n');
    }
    expect(
      '$written\n',
      snapshot.readAsStringSync(),
      reason:
          'a statement or its plan changed: read the plans, then '
          'UPDATE_PLANS=1 dart test test/encrypted_database_plans_test.dart',
    );
  });

  group('a whole read of the records is caught', () {
    late Database db;
    setUp(() => db = _schema());
    tearDown(() => db.close());
    Set<String> of(String sql) => _unmeant(sql, _plan(db, sql));

    test('as a book opened before review 152', () {
      // rowsBut: every row tested to find the few others.
      expect(of('SELECT * FROM rows WHERE shelf <> ? ORDER BY seq'), {'rows'});
      // placeFromEnd: half the rows walked back from the end.
      expect(
        of(
          'SELECT seq FROM rows WHERE +shelf = ? ORDER BY seq DESC '
          'LIMIT 1 OFFSET ?',
        ),
        {'rows'},
      );
      // The ranges of the index without `+seq`: ordered by seq, the
      // planner reads the table in that order instead.
      expect(
        of('SELECT * FROM rows WHERE shelf < ?1 OR shelf > ?1 ORDER BY seq'),
        {'rows'},
      );
    });

    test('under an alias (review 150 R150-1)', () {
      const aliased = 'SELECT r.* FROM rows r WHERE r.shelf <> ?';
      expect(_plan(db, aliased), contains('SCAN r'));
      expect(of(aliased), {'rows'});
      expect(of('SELECT r.* FROM rows AS r WHERE r.body = ?'), {'rows'});
      // On purpose only as written: the same read under an alias is not.
      expect(of('SELECT * FROM rows r ORDER BY seq'), {'rows'});
    });

    test('and the same reads through an index are not', () {
      expect(of(rowsButQuery), isEmpty);
      expect(
        of('SELECT * FROM rows r WHERE r.shelf = ? AND r.id = ?'),
        isEmpty,
      );
      expect(
        of('SELECT * FROM rows WHERE seq > ? ORDER BY seq LIMIT ?'),
        isEmpty,
      );
    });
  });

  test('the statements of a source are read as Dart reads its literals', () {
    const source = r"""
// 'SELECT not this' in a comment
/* nor 'SELECT this' */
const a = 'SELECT a FROM rows '
    // between them
    "WHERE b = ?";
String b(int n) =>
    'SELECT x FROM rows WHERE +shelf IN '
    '(${List.filled(n, '?').join(', ')}) AND seq > ?';
const c = '''
  UPDATE rows
  SET body = ?''';
final d = "INSERT INTO meta VALUES ('$_key', 0)";
final e = 'DELETE FROM rows WHERE id = \'it\'';
final f = 'not SQL';
const g = 'CREATE TABLE t (x)';
""";
    expect(sqlStatements(source), [
      'SELECT a FROM rows WHERE b = ?',
      'SELECT x FROM rows WHERE +shelf IN (?) AND seq > ?',
      'UPDATE rows SET body = ?',
      "INSERT INTO meta VALUES ('?', 0)",
      "DELETE FROM rows WHERE id = 'it'",
    ]);
    expect(createStatements(source), ['CREATE TABLE t (x)']);
  });
}
