// Review 152 R152-1: what a book's opening reads of the records table
// before it decodes a row (`ApartStore.rowsBut`, `ApartStore.ends`), as
// rows tested, not time: the same on any machine. Each row the planner
// reaches is counted by a view of the table that counts as it is read,
// so the plan counted is the plan the store runs.
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// The book of the gate: 100,000 entries, and 200 records of the shelves
/// of few records, a hundred before them, a hundred among them and the
/// rest after, on shelves sorting before `entry` and after it.
const _entries = 100000;

void main() {
  late Directory directory;
  late File file;
  late StorageKey key;
  final opened = <EncryptedDatabase>[];

  EncryptedDatabase open() {
    final store = EncryptedDatabase.open(file, key);
    opened.add(store);
    return store;
  }

  /// A connection of its own to the store's file, as the store's.
  Database raw() {
    final database = sqlite3.open(file.path);
    addTearDown(database.close);
    database.execute('PRAGMA key = "x\'${key.hex}\'"');
    return database;
  }

  setUp(() {
    directory = Directory.systemTemp.createTempSync('opening-reads-');
    file = File('${directory.path}/ledger.db');
    key = StorageKey.random();
  });

  tearDown(() {
    for (final store in opened) {
      store.close();
    }
    opened.clear();
    directory.deleteSync(recursive: true);
  });

  test('at 100,000 entries the opening tests at most 1,000 rows to find '
      'the other records and where to split', () {
    open()
      ..write((w) {
        void few(int i) =>
            w.put(i.isEven ? 'account' : 'trash', 'f$i', '{"n":$i}');
        for (var i = 0; i < 100; i++) {
          few(i);
        }
        for (var i = 0; i < _entries; i++) {
          w.put('entry', 'e$i', '{"n":$i}');
          if (i % 2000 == 0) few(100 + i ~/ 2000);
        }
        for (var i = 150; i < 200; i++) {
          few(i);
        }
      })
      ..close();
    final database = raw();
    var tested = 0;
    database
      ..createFunction(
        functionName: 'tested',
        argumentCount: const AllowedArgumentCount(1),
        deterministic: false,
        function: (_) {
          tested++;
          return 1;
        },
      )
      // Shadows the table for this connection alone: what reads `rows`
      // reads it through the view, the view's condition met by every row
      // reached, and the plan otherwise the table's (checked below).
      ..execute(
        'CREATE TEMP VIEW rows AS SELECT * FROM main.rows WHERE tested(seq)',
      );
    String plan(String sql, List<Object?> args) => [
      for (final r in database.select('EXPLAIN QUERY PLAN $sql', args))
        (r['detail'] as String).replaceAll('main.rows', 'rows'),
    ].join(' | ');
    ({int rows, int tested}) count(String sql, List<Object?> args) {
      tested = 0;
      final found = database.select(sql, args);
      return (rows: found.length, tested: tested);
    }

    final others = count(rowsButQuery, ['entry']);
    expect(others.rows, 200);
    expect(others.tested, lessThanOrEqualTo(1000));
    expect(plan(rowsButQuery, ['entry']), contains('MULTI-INDEX OR'));
    for (final ends in [firstPlaceQuery, lastPlaceQuery]) {
      expect(count(ends, []), (rows: 1, tested: 1), reason: ends);
      expect(plan(ends, []), 'SEARCH rows', reason: ends);
    }

    // What they replace tested every row, or half of them: the count
    // above is of rows reached, not of rows kept.
    final before = count('SELECT * FROM rows WHERE shelf <> ? ORDER BY seq', [
      'entry',
    ]);
    expect(before, (rows: 200, tested: _entries + 200));
    final fromEnd = count(
      'SELECT seq FROM rows WHERE +shelf = ? ORDER BY seq DESC '
      'LIMIT 1 OFFSET ?',
      ['entry', _entries ~/ 2 - 1],
    );
    expect(fromEnd.tested, greaterThan(_entries ~/ 2));

    // Through the view, each plan is the table's own.
    database.execute('DROP VIEW temp.rows');
    expect(plan(rowsButQuery, ['entry']), contains('MULTI-INDEX OR'));
    for (final ends in [firstPlaceQuery, lastPlaceQuery]) {
      expect(plan(ends, []), 'SEARCH rows', reason: ends);
    }
  });

  group('rowsBut reads what `shelf <> ?` read, in the order kept', () {
    /// The rows of a store of [rows] at their places: every row but the
    /// entries as `rowsBut` reads them on a worker, and as a read of every
    /// row leaves them.
    Future<(String, String)> butEntries(List<(int, String)> rows) async {
      final store = open()
        ..write((w) {
          for (final (seq, shelf) in rows) {
            w.putAt(shelf, '$shelf$seq', 'body $seq', seq);
          }
        });
      String said(Iterable<StoredRow> rows) =>
          rows.map((r) => '${r.seq} ${r.shelf} ${r.body}').join(', ');
      return (
        await store.workApart(_rowsButEntries),
        said(store.rows().where((r) => r.shelf != 'entry')),
      );
    }

    final layouts = {
      'before the entries': [
        (1, 'account'),
        (2, 'trash'),
        (3, 'entry'),
        (4, 'entry'),
      ],
      'after them': [(1, 'entry'), (2, 'entry'), (3, 'category'), (4, 'zz')],
      'among them': [
        (1, 'entry'),
        (2, 'trash'),
        (5, 'entry'),
        (7, 'account'),
        (9, 'entry'),
      ],
      'on shelves named next to the entries': [
        (1, 'entr'),
        (2, 'entry'),
        (3, 'entry '),
        (4, 'entryx'),
        (5, 'Entry'),
        (6, ''),
        (7, 'entry'),
      ],
      'none but entries': [(1, 'entry'), (2, 'entry')],
      'no entries': [(3, 'account'), (1, 'trash')],
      'nothing': <(int, String)>[],
    };
    for (final MapEntry(key: name, value: rows) in layouts.entries) {
      test(name, () async {
        final (read, kept) = await butEntries(rows);
        expect(read, kept);
        final others = rows.where((r) => r.$2 != 'entry').length;
        expect(read.isEmpty ? 0 : read.split(', ').length, others);
      });
    }
  });

  test('ends are the first and last places of any record', () async {
    final store = open();
    expect(await store.workApart(_ends), isNull);
    store.write((w) {
      w
        ..putAt('account', 'a', '{}', 4)
        ..putAt('entry', 'e', '{}', 9)
        ..putAt('trash', 't', '{}', 2);
    });
    expect(await store.workApart(_ends), (first: 2, last: 9));
    store.write((w) => w.drop('trash', 't'));
    expect(await store.workApart(_ends), (first: 4, last: 9));
  });
}

Future<String> _rowsButEntries(ApartStore store) async => store
    .rowsBut('entry')
    .map((r) => '${r.seq} ${r.shelf} ${r.body}')
    .join(', ');

Future<({int first, int last})?> _ends(ApartStore store) async => store.ends();
