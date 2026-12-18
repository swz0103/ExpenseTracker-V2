import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:storage/old_journal.dart';
import 'package:storage/src/encrypted_database.dart'
    show connectionOf, readPagedWith;
import 'package:storage/src/paged_read.dart'
    show PagedHooks, PagedStep, pagedSelect;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// A paged read (`EncryptedDatabase.readPaged`) beside the other work on
/// its one connection: writes that read what the connection says of the
/// statement before, an old journal let go, a transaction left open
/// (review 153).
void main() {
  late Directory dir;
  var n = 0;

  setUp(() => dir = Directory.systemTemp.createTempSync('paged-beside-'));
  tearDown(() => dir.deleteSync(recursive: true));

  EncryptedDatabase withRows(int count, {String pad = ''}) =>
      EncryptedDatabase.open(
        File('${dir.path}/l${n++}.db'),
        StorageKey.random(),
      )..write((w) {
        for (var i = 0; i < count; i++) {
          w.put('entry', 'e$i', '{"n":$i$pad}');
        }
      });

  test(
    'a move that finds nothing to move puts the record as new while '
    'paged reads go on beside it: never lost (review 153 R153-1)',
    timeout: const Timeout(Duration(minutes: 2)),
    () async {
      final store = withRows(3000);
      var reading = true;
      var reads = 0;
      // A page at a time: a worker as busy beside the writes as it gets.
      final reader = () async {
        while (reading) {
          await store.readPaged(_count, page: 1, tries: 1);
          reads++;
        }
      }();
      var moves = 0;
      final lost = <String>[];
      final watch = Stopwatch()..start();
      while (watch.elapsed < const Duration(seconds: 12)) {
        for (var k = 0; k < 100; k++) {
          final id = 'm${moves++}';
          // Not in the trash: kept as new on `entry`.
          store.write((w) => w.move('trash', 'entry', id, '{}'));
          if (store.row('entry', id) == null) lost.add(id);
        }
        await Future<void>.delayed(Duration.zero);
      }
      reading = false;
      await reader;
      expect(reads, greaterThan(0));
      expect(lost, isEmpty, reason: '${lost.length} of $moves moves lost');
      store.close();
    },
  );

  test('an old journal let go while a backup reads a page is emptied, its '
      'tables dropped once the read is done, never failing it (review 153 '
      'R153-2)', () async {
    final store = withRows(3000, pad: ',"pad":"${'x' * 200}"');
    keepOldJournal(store, intents: 100);
    final started = '${dir.path}/started';
    final go = '${dir.path}/go';
    final reading = store.readPaged(_pausedAfterOne(started, go), page: 100);
    while (!File(started).existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    // Dropping a table while a page is read would be refused
    // (SQLITE_LOCKED): only the rows are let go meanwhile.
    expect(await store.letGoJournalApart(), (cleared: true, compacted: false));
    expect(store.holdsJournal, isTrue, reason: 'its tables and room owed');
    File(go).createSync();
    expect(await reading, 3000);
    expect(await store.letGoJournalApart(), (cleared: false, compacted: true));
    expect(store.holdsJournal, isFalse);
    store.close();
  });

  test('a read waiting for a transaction left open stops when the store '
      'closes (review 153 R153-3)', () async {
    final store = withRows(5);
    // A transaction open on this isolate, never ended here.
    connectionOf(store).execute('BEGIN');
    final reading = store.readPaged(_count, page: 2);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    store.close();
    await expectLater(
      reading.timeout(const Duration(seconds: 10)),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('closed'),
        ),
      ),
    );
    expect(store.isOpen, isFalse);
  });

  test('the pages are gone through once: a second time is refused, never '
      'read as the book is now (review 153 R153-7)', () async {
    final store = withRows(5);
    expect(await store.readPaged(_twice, page: 2), 'refused after 5');
    store.close();
  });

  test('what a paged read waits for beside it has a limit: a transaction '
      'never ended fails the read (review 153 R153-3)', () async {
    final store = withRows(5);
    connectionOf(store).execute('BEGIN');
    await expectLater(
      readPagedWith(
        store,
        _count,
        page: 2,
        hooks: const PagedHooks(openWaitMost: Duration(milliseconds: 300)),
      ).timeout(const Duration(seconds: 10)),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', contains('open')),
      ),
    );
    store.close();
  });

  test('records changed by work apart in pages already read are neither '
      'kept aside nor counted: the read is made once, of the book as it '
      'started (review 154 R154-1)', () async {
    final store = withRows(3000);
    final told = ReceivePort();
    final apart = File('${dir.path}/apart');
    final past = File('${dir.path}/past');
    final worked = File('${dir.path}/worked');
    var attempts = 0;
    Future<void>? work;
    told.listen((message) {
      if (message == 'attempt') {
        attempts++;
        // Work apart starts while the read goes on, and waits for it to
        // have read past the records it changes.
        work ??= store.workApart(_touchReadWhen(past.path));
        apart.createSync();
      }
    });
    final read = await store.readPaged(
      _slowly(told.sendPort, apart.path, past.path, worked.path),
      page: 100,
      tries: 2,
      aside: 50,
    );
    told.close();
    // The read went on as the work wrote, and was not made again after.
    expect(attempts, 1);
    expect(read, 'rows 3000, as they started 3000');
    await work;
    store.close();
  });

  test('a paged read with nothing written beside it reads every page once '
      '(review 154 R154-2)', () async {
    for (final (rows, page) in [(30000, 1000), (3000, 10)]) {
      final store = withRows(rows);
      final steps = ReceivePort();
      final seen = <String, int>{};
      steps.listen(
        (step) => seen.update('$step', (n) => n + 1, ifAbsent: () => 1),
      );
      final send = steps.sendPort;
      expect(
        await readPagedWith(
          store,
          _count,
          page: page,
          hooks: PagedHooks(steps: (step) => send.send(step.name)),
        ),
        rows,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      steps.close();
      // Each page about to be read, then read: never twice.
      expect(seen['page'], rows ~/ page + 1);
      expect(seen['rows'], seen['page'], reason: 'page $page: $seen');
      store.close();
    }
  });

  test('a rollback that stops the look at whether the read was lost '
      '(SQLITE_ABORT_ROLLBACK) has the page read again, never fails the '
      'read (review 154 R154-3)', () async {
    final store = withRows(30);
    expect(
      await readPagedWith(
        store,
        _count,
        page: 10,
        tries: 1,
        hooks: const PagedHooks(steps: _abortStateOnce),
      ),
      30,
    );
    store.close();
  });

  group('the connection is shared by threads (review 153 R153-1)', () {
    final lib = Directory('lib');
    String source(String name) => File('${lib.path}/$name').readAsStringSync();

    test('nothing in any package reads what the connection says of the '
        'statement before (changes(), the row last put): another thread '
        'may have run one since (review 154 R154-4)', () {
      final reads = RegExp(
        r'updatedRows|lastInsertRowId|(?<!total_)changes\(\)|'
        r'last_insert_rowid',
      );
      final trees = [
        for (final top in ['apps', 'packages', 'modules', 'infrastructure'])
          Directory('../../$top'),
      ];
      final files = [
        for (final tree in trees)
          for (final file in tree.listSync(recursive: true).whereType<File>())
            if (file.path.endsWith('.dart') &&
                file.path.contains('/lib/') &&
                !file.path
                    .split('/')
                    .any(
                      (part) =>
                          part == 'build' || part.startsWith('.dart_tool'),
                    ))
              file,
      ];
      // This package's own sources among them: the scan reaches them.
      expect(files.where((f) => f.path.endsWith('/paged_read.dart')), [
        isA<File>(),
      ]);
      final found = [
        for (final file in files)
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (!line.trimLeft().startsWith('//') && reads.hasMatch(line))
              '${file.path}:${i + 1}: $line',
      ];
      expect(found, isEmpty);
    });

    test("a paged read's worker only reads: every statement it runs goes "
        'through the check that it changes nothing (review 154 R154-4)', () {
      final worker = source('src/paged_read.dart')
          .split('final class _PagedReader')[1]
          .split('ResultSet pagedSelect(')[0];
      final uses = RegExp(r'_db\b[^,;)]*').allMatches(worker).map((m) => m[0]);
      expect(uses.toSet(), {'_db', '_db.autocommit'});
      expect(worker, contains('pagedSelect(_db, sql, parameters)'));
      expect(RegExp(r'\bsqlite3\b').hasMatch(worker), isFalse);
    });

    test('the check a paged read runs its statements through refuses one '
        'that writes before it runs (review 154 R154-4)', () {
      final db = sqlite3.openInMemory()
        ..execute('CREATE TABLE t (a INTEGER)')
        ..execute('INSERT INTO t VALUES (1)');
      expect(pagedSelect(db, 'SELECT a FROM t').single['a'], 1);
      for (final write in [
        'UPDATE t SET a = 2 RETURNING a',
        'INSERT INTO t VALUES (3) RETURNING a',
        'DELETE FROM t',
        'CREATE TABLE u (b)',
        'PRAGMA user_version = 4',
        'WITH x AS (SELECT 1) DELETE FROM t',
      ]) {
        expect(() => pagedSelect(db, write), throwsStateError, reason: write);
      }
      expect(db.select('SELECT a FROM t').single['a'], 1);
      expect(
        db.select('SELECT count(*) AS n FROM sqlite_master').single['n'],
        1,
      );
      expect(db.userVersion, 0);
      db.close();
    });

    test('the check refuses what SQLite counts as read-only but changes the '
        'connection every thread uses: a transaction begun, a database '
        'attached, a setting (review 156 R156-2)', () {
      final db = sqlite3.openInMemory()
        ..execute('CREATE TABLE t (a INTEGER)')
        ..execute('INSERT INTO t VALUES (1)');
      String settings() => [
        for (final p in ['synchronous', 'query_only', 'foreign_keys'])
          '${db.select('PRAGMA $p').single.values.single}',
      ].join(' ');
      final before = settings();
      for (final change in [
        'BEGIN',
        'BEGIN DEFERRED',
        'SAVEPOINT s',
        "ATTACH ':memory:' AS x",
        'DETACH main',
        'PRAGMA synchronous = OFF',
        'PRAGMA query_only = 1',
        'PRAGMA foreign_keys = 1',
        'PRAGMA locking_mode = NORMAL',
        'PRAGMA temp_store = FILE',
        'PRAGMA optimize',
        'REINDEX',
        '/* SELECT */ BEGIN',
        '-- SELECT\nBEGIN',
        'VALUES (1)',
        'EXPLAIN SELECT a FROM t',
      ]) {
        expect(() => pagedSelect(db, change), throwsStateError, reason: change);
        expect(db.autocommit, isTrue, reason: change);
      }
      expect(settings(), before);
      expect(db.select('PRAGMA database_list').map((r) => r['name']), ['main']);
      // What the worker runs, and a query after a comment, still run.
      for (final query in [
        'SELECT total_changes()',
        '  -- a comment\n  select a FROM t',
        '/* a\n comment */ SELECT a FROM t',
        'WITH x AS (SELECT a FROM t) SELECT a FROM x',
      ]) {
        expect(pagedSelect(db, query), hasLength(1), reason: query);
      }
      db.close();
    });

    test('the seams tests set a paged read going with are not exported', () {
      final exports = source('storage.dart');
      for (final seam in ['PagedStep', 'PagedHooks', 'readPagedWith']) {
        expect(
          RegExp('show[^;]*\\b$seam\\b').hasMatch(exports),
          isFalse,
          reason: seam,
        );
      }
      expect(exports, contains('hide readPagedWith'));
      // Flagged by the analyzer anywhere but a test, also imported from
      // `src/` (review 154 R154-4).
      expect(
        source('src/encrypted_database.dart'),
        contains('@visibleForTesting\nFuture<T> readPagedWith<T>('),
      );
    });
  });
}

/// How many records there are, as the pages give them.
Future<int> _count(PagedSnapshot s) async {
  var n = 0;
  for (final p in s.pages) {
    n += p.length;
  }
  return n;
}

/// Reads a page, says so ([started]), waits for [go], then reads the
/// rest: how many records.
Future<int> Function(PagedSnapshot) _pausedAfterOne(
  String started,
  String go,
) => (snapshot) async {
  var n = 0;
  for (final page in snapshot.pages) {
    n += page.length;
    if (!File(started).existsSync()) {
      File(started).createSync();
      _waitFor(go);
    }
  }
  return n;
};

/// The pages gone through, then once more.
Future<String> _twice(PagedSnapshot s) async {
  final first = s.pages.expand((p) => p).length;
  try {
    final again = s.pages.expand((p) => p).length;
    return 'read again: $first then $again';
  } on StateError {
    return 'refused after $first';
  }
}

/// Says each attempt, waits for the work apart to start, reads 14 pages
/// of 100 (past e1399), says so, waits for the work to be done, then
/// reads the rest: how many records, and how many as they started.
Future<String> Function(PagedSnapshot) _slowly(
  SendPort told,
  String apart,
  String past,
  String worked,
) => (snapshot) async {
  told.send('attempt');
  _waitFor(apart);
  var n = 0;
  var started = 0;
  var pages = 0;
  for (final page in snapshot.pages) {
    for (final r in page) {
      n++;
      if (r.body == '{"n":${r.id.substring(1)}}') started++;
    }
    if (++pages == 14) {
      File(past).createSync();
      _waitFor(worked);
    }
  }
  return 'rows $n, as they started $started';
};

/// Work apart that waits for [past], then changes e300..e1299 one write
/// at a time, then says it is done (`worked`, beside [past]).
Future<void> Function(ApartStore) _touchReadWhen(String past) => (store) async {
  _waitFor(past);
  for (var i = 300; i < 1300; i++) {
    store.writeWith((w) => w.put('entry', 'e$i', '{"x":$i}'), counts: false);
  }
  File('${File(past).parent.path}/worked').createSync();
};

void _waitFor(String path) {
  final watch = Stopwatch()..start();
  while (!File(path).existsSync()) {
    if (watch.elapsed > const Duration(seconds: 60)) {
      throw StateError('$path never came');
    }
    sleep(const Duration(milliseconds: 2));
  }
}

/// Whether this worker's look at the read's state was stopped yet.
var _aborted = false;

/// The first look at whether the read was lost is stopped as a rollback
/// beside it stops it (SQLITE_ABORT_ROLLBACK).
void _abortStateOnce(PagedStep step) {
  if (step != PagedStep.state || _aborted) return;
  _aborted = true;
  throw SqliteException(
    extendedResultCode: 516,
    message: 'abort due to ROLLBACK',
  );
}
