import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart' show Database, SqliteException, sqlite3;
import 'package:storage/src/encrypted_database.dart'
    show readPagedWith, triggersOf;
import 'package:storage/src/paged_read.dart'
    show
        PagedHooks,
        PagedStep,
        endPagedReads,
        preparePagedReads,
        startPagedRead;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// What a write costs beside the paged reads (review 156 R156-1): the
/// triggers that keep records aside are on the connection only while a
/// read is registered, and a write prepares each of its statements once.
/// And a read that fails to start holds nothing (R156-3).
void main() {
  late Directory dir;
  var n = 0;

  setUp(() => dir = Directory.systemTemp.createTempSync('paged-triggers-'));
  tearDown(() => dir.deleteSync(recursive: true));

  EncryptedDatabase withRows(int count) =>
      EncryptedDatabase.open(
        File('${dir.path}/l${n++}.db'),
        StorageKey.random(),
      )..write((w) {
        for (var i = 0; i < count; i++) {
          w.put('entry', 'e$i', '{"n":$i}');
        }
      });

  const triggers = ['paged_delete', 'paged_insert', 'paged_update'];

  test('a store opened keeps no triggers on its records, a read keeps them '
      'while it is registered, and the last read ended drops them '
      '(review 156 R156-1)', () async {
    final store = withRows(30);
    expect(triggersOf(store), isEmpty);
    final signs = Directory('${dir.path}/signs')..createSync();
    final at = ReceivePort();
    final reached = at.first;
    // The first read waits at its second page until told to go on.
    final first = readPagedWith(
      store,
      _bodies,
      page: 10,
      tries: 1,
      hooks: PagedHooks(steps: _waitsAtSecondPage(signs.path, at.sendPort)),
    );
    await reached;
    expect(triggersOf(store), triggers);
    // Written while it waits: kept aside, as ever.
    store.write((w) {
      w.put('entry', 'e25', '{"changed":1}');
      w.drop('entry', 'e26');
      w.put('entry', 'new', '{}');
    });
    // A second read, begun and ended meanwhile, leaves them to the first.
    expect(await store.readPaged(_bodies), contains('30: '));
    expect(triggersOf(store), triggers);
    File('${signs.path}/go').createSync();
    final read = await first;
    expect(
      read,
      '30: ${[for (var i = 0; i < 30; i++) 'e$i {"n":$i}'].join(', ')}',
    );
    expect(triggersOf(store), isEmpty);
    // And a write after it changes the records with none.
    store.write((w) => w.put('entry', 'e1', '{"after":1}'));
    expect(triggersOf(store), isEmpty);
    expect(await store.readPaged(_bodies), contains('e1 {"after":1}'));
    expect(triggersOf(store), isEmpty);
    store.close();
  });

  test('a write prepares each statement it runs once, however many records '
      'it changes (review 156 R156-1)', () {
    final store = withRows(10);
    int write() {
      var prepared = 0;
      store.write((w) {
        for (var i = 0; i < 1000; i++) {
          w.put('entry', 'p$i', '{"n":$i}');
          w.move('entry', 'trash', 'p$i', '{"t":$i}');
          w.putAt('entry', 'q$i', '{}', 100000 + i);
          w.drop('entry', 'q$i');
          w.owe('entry', 'p$i');
        }
        w.setMeta('book', 3);
        prepared = w.prepared;
      });
      return prepared;
    }

    // put, putAt's look and insert, move's look and update, the drop
    // (move's too), owe, setMeta: 8 for 5,000 changes and more.
    expect(write(), 8);
    store.close();
  });

  test('a statement prepared before the triggers are made runs them once '
      'they are, and none once they are dropped: SQLite prepares it again '
      '(what lets a write keep its statements)', () {
    final db = _ledger()..execute("INSERT INTO rows VALUES (1, 'e', 'a', '')");
    final change = db.prepare(
      'UPDATE rows SET body = ? WHERE seq = 1',
      persistent: true,
    );
    addTearDown(change.close);
    change.execute(['before']);
    final start = startPagedRead(db, 1, most: null);
    change.execute(['x']);
    expect(_count(db, 'paged_before'), 1);
    endPagedReads(db, [start.read]);
    expect(_count(db, "sqlite_temp_master WHERE type = 'trigger'"), 0);
    // A read registered by hand, with no triggers: nothing kept.
    db.execute('INSERT INTO paged_read (read, top, at) VALUES (9, 99, 0)');
    change.execute(['y']);
    expect(_count(db, 'paged_before'), 0);
  });

  test('a read whose facts cannot be read registers nothing and keeps no '
      'triggers: no record kept aside until the store closes (review 156 '
      'R156-3)', () {
    final db = _ledger()..execute('DROP TABLE meta');
    expect(
      () => startPagedRead(db, 1, most: null),
      throwsA(isA<SqliteException>()),
    );
    expect(_count(db, 'paged_read'), 0);
    expect(_count(db, "sqlite_temp_master WHERE type = 'trigger'"), 0);
    db.execute("INSERT INTO rows VALUES (1, 'e', 'a', '')");
    db.execute("UPDATE rows SET body = 'x' WHERE seq = 1");
    expect(_count(db, 'paged_before'), 0);
  });

  test('a read whose registration fails frees its place and drops the '
      'triggers when no other read is registered (review 156 R156-3)', () {
    final db = _ledger()
      ..execute(
        'CREATE TEMP TRIGGER refuse BEFORE INSERT ON paged_read '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
    expect(
      () => startPagedRead(db, 1, most: null),
      throwsA(isA<SqliteException>()),
    );
    expect(_count(db, 'paged_read'), 0);
    expect(
      _count(
        db,
        "sqlite_temp_master WHERE type = 'trigger' AND name <> 'refuse'",
      ),
      0,
      reason: 'the triggers of a read never started are dropped',
    );
  });
}

/// A connection with the store's records and facts, and the paged reads'
/// tables.
Database _ledger() {
  final db = sqlite3.openInMemory()
    ..execute(
      'CREATE TABLE rows (seq INTEGER PRIMARY KEY AUTOINCREMENT, '
      'shelf TEXT NOT NULL, id TEXT NOT NULL, body TEXT NOT NULL, '
      'UNIQUE (shelf, id))',
    )
    ..execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value INTEGER)')
    ..execute("INSERT INTO meta VALUES ('revision', 0)");
  preparePagedReads(db);
  addTearDown(db.close);
  return db;
}

int _count(Database db, String from) =>
    db.select('SELECT count(*) AS n FROM $from').single['n'] as int;

/// The records as the pages give them.
Future<String> _bodies(PagedSnapshot s) async {
  final rows = [
    for (final p in s.pages)
      for (final r in p) '${r.id} ${r.body}',
  ];
  return '${s.count}: ${rows.join(', ')}';
}

/// Says it reached the second page, then waits there for `go` in [signs].
void Function(PagedStep) _waitsAtSecondPage(String signs, SendPort at) {
  var pages = 0;
  return (step) {
    if (step != PagedStep.page || ++pages != 2) return;
    at.send(null);
    while (!File('$signs/go').existsSync()) {
      sleep(const Duration(milliseconds: 2));
    }
  };
}
