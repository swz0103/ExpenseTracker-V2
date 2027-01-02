import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// A paged read (`EncryptedDatabase.readPaged`):
/// the book read a page at a time on a worker, the store not
/// held, one state of the book all the same.
void main() {
  late Directory dir;
  var n = 0;

  setUp(() => dir = Directory.systemTemp.createTempSync('paged-read-'));
  tearDown(() => dir.deleteSync(recursive: true));

  EncryptedDatabase open() => EncryptedDatabase.open(
    File('${dir.path}/l${n++}.db'),
    StorageKey.random(),
  );

  EncryptedDatabase withRows(int count) => open()
    ..write((w) {
      for (var i = 0; i < count; i++) {
        w.put('entry', 'e$i', '{"n":$i}');
      }
    });

  /// Each time the worker reads its first page it hands a port here and
  /// waits for it: [between] runs then, on this isolate, the attempt it
  /// interrupted told by its number from 1.
  Future<String> pausing(
    EncryptedDatabase store,
    void Function(int attempt) between, {
    int tries = 3,
    int aside = pagedReadAside,
  }) async {
    final told = ReceivePort();
    var attempt = 0;
    told.listen((go) {
      between(++attempt);
      (go as SendPort).send(null);
    });
    try {
      final read = await store.readPaged(
        _pausingAfterFirst(told.sendPort),
        page: 2,
        tries: tries,
        aside: aside,
      );
      return '$read (attempt $attempt)';
    } finally {
      told.close();
    }
  }

  test('every record in order, a page at a time, with the facts of the '
      'book; the store never held', () async {
    final store = withRows(5);
    store.write(
      (w) => w.setMeta(EncryptedDatabase.bookVersionKey, 4),
      counts: false,
    );
    final reading = store.readPaged(_said, page: 2);
    expect(store.busyApart, isFalse);
    expect(await reading, '1 4 1 5: e0 e1|e2 e3|e4');
    store.close();
  });

  test('a save while it reads goes in at once; the read is the book as it '
      'started, read once', () async {
    final store = withRows(5);
    final read = await pausing(store, (attempt) {
      // Not held: the save is kept now, not after the read.
      expect(store.busyApart, isFalse);
      store.write((w) => w.put('entry', 'late', '{}'));
    });
    expect(read, '1 5: e0 e1|e2 e3|e4 (attempt 1)');
    expect(store.count, 6);
    store.close();
  });

  test('every kind of write while it reads leaves the read the book as it '
      'started: a record changed, dropped, moved or put in a free place, '
      'a price, a write rolled back', () async {
    final store = withRows(5);
    final seqOf = {for (final r in store.rows()) r.id: r.seq};
    final told = ReceivePort();
    told.listen((go) {
      store
        ..write((w) => w.put('entry', 'e3', '{"changed":true}'))
        ..write((w) => w.put('entry', 'e1', '{"read":"already"}'))
        ..write((w) => w.move('entry', 'trash', 'e2', '{"trashed":true}'))
        ..write((w) => w.drop('entry', 'e4'))
        // Put back where e4 stood: an undo's place.
        ..write((w) => w.putAt('entry', 'u', '{}', seqOf['e4']!))
        ..write((w) => w.put('price', 'p', '{}'), counts: false);
      expect(
        () => store.write((w) {
          w.put('entry', 'e0', '{"gone":true}');
          throw StateError('given up');
        }),
        throwsStateError,
      );
      (go as SendPort).send(null);
    });
    try {
      expect(
        await store.readPaged(_bodiesPausing(told.sendPort), page: 2, tries: 1),
        '1 5: entry/e0 {"n":0}, entry/e1 {"n":1}, entry/e2 {"n":2}, '
        'entry/e3 {"n":3}, entry/e4 {"n":4}',
      );
    } finally {
      told.close();
    }
    expect(store.revision, 6);
    expect(store.count, 6);
    // Nothing is left kept aside once it is done.
    expect(
      await store.readPaged(_bodies, page: 2),
      '6 6: entry/e0 {"n":0}, entry/e1 {"read":"already"}, '
      'trash/e2 {"trashed":true}, entry/e3 {"changed":true}, '
      'entry/u {}, price/p {}',
    );
    store.close();
  });

  test('a record put while it reads in a place free before it started is '
      'not of the book it reads', () async {
    final store = withRows(5);
    final place = store.row('entry', 'e3')!.seq;
    store.write((w) => w.drop('entry', 'e3'));
    final read = await pausing(
      store,
      (attempt) => store.write((w) => w.putAt('entry', 'u', '{}', place)),
    );
    expect(read, '2 4: e0 e1|e2|e4 (attempt 1)');
    expect([for (final r in store.rows()) r.id], ['e0', 'e1', 'e2', 'u', 'e4']);
    store.close();
  });

  test('more changed than it keeps aside: the read is made again; the last '
      'keeps aside all, and never holds the store', () async {
    final store = withRows(5);
    var saved = false;
    final read = await pausing(store, (attempt) {
      expect(store.busyApart, isFalse);
      if (attempt < 3) {
        store.write((w) {
          w.put('entry', 'e3', '{"a":$attempt}');
          w.put('entry', 'e4', '{"a":$attempt}');
        });
        return;
      }
      // The last: a save goes in at once, more than [aside] changed.
      store
        ..write((w) => w.put('entry', 'e3', '{"last":true}'))
        ..write((w) => w.put('entry', 'e4', '{"last":true}'))
        ..write((w) => w.put('entry', 'never', '{}'));
      saved = true;
    }, aside: 1);
    expect(saved, isTrue);
    expect(read, '3 5: e0 e1|e2 e3|e4 (attempt 3)');
    expect(store.busyApart, isFalse);
    expect(store.count, 6);
    store.close();
  });

  test('the store is never held, the last attempt included: a save waits '
      'for nothing while a large book is read and sealed slowly', () async {
    final store = withRows(3000);
    final seen = <bool>[];
    var saves = 0;
    var slowest = Duration.zero;
    final reading = store.readPaged(_slowly, page: 100, tries: 1);
    var done = false;
    unawaited(reading.whenComplete(() => done = true));
    while (!done) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      seen.add(store.busyApart);
      final watch = Stopwatch()..start();
      // What the book's writes wait for (SqlLedgerDataSource._whenQuiet).
      while (store.busyApart) {
        await store.idle;
      }
      store.write((w) => w.put('entry', 'e${saves % 3000}', '{"s":$saves}'));
      saves++;
      if (watch.elapsed > slowest) slowest = watch.elapsed;
    }
    final (count, rows, changed) = await reading;
    expect(seen, isNot(contains(true)), reason: 'never held');
    expect(saves, greaterThan(5));
    expect(slowest, lessThan(const Duration(milliseconds: 500)));
    expect((count, rows, changed), (3000, 3000, 0), reason: 'as it started');
    store.close();
  });

  test('records rewritten on another worker while it reads, in many '
      'transactions, one rolled back: read as they were', () async {
    final store = withRows(2000);
    final reading = store.readPaged(_slowly, page: 50, tries: 1);
    await store.workApart(_rewriting);
    final (count, rows, changed) = await reading;
    expect((count, rows, changed), (2000, 2000, 0));
    expect(store.row('entry', 'e1999')!.body, '{"w":19}');
    store.close();
  });

  test('closed while it reads: closed once the read is done, and not read '
      'again', () async {
    final store = withRows(5);
    final read = pausing(store, (attempt) {
      store.write((w) => w.put('entry', 'late', '{}'));
      store.close();
      expect(store.isOpen, isFalse);
      expect(
        () => store.write((w) => w.put('entry', 'after', '{}')),
        throwsStateError,
      );
    });
    await expectLater(read, throwsStateError);
    expect(() => store.rows(), throwsStateError);
  });

  test('closed while it reads, nothing saved: the read stops at its next '
      'page, the file let go of then', () async {
    final store = withRows(5);
    final read = pausing(store, (attempt) {
      store.close();
      expect(store.isOpen, isFalse);
    });
    await expectLater(read, throwsStateError);
    expect(() => store.rows(), throwsStateError);
  });

  test('closed while a read-only work apart runs beside it: the read stops '
      'once the work is done, the file let go of then', () async {
    final key = StorageKey.random();
    final file = File('${dir.path}/beside.db');
    final store = EncryptedDatabase.open(file, key)
      ..write((w) {
        for (var i = 0; i < 40; i++) {
          w.put('entry', 'e$i', '{}');
        }
      });
    final told = ReceivePort();
    final ports = StreamIterator(told);
    final reading = store.readPaged(_pagesTold(told.sendPort), page: 5);
    expect(await ports.moveNext(), isTrue);
    final first = ports.current as SendPort;
    final work = store.workApart(_countsEntries);
    store.close();
    expect(await work, 40);
    expect(store.isOpen, isFalse);
    // Each page after the close hands a port: none should come.
    var after = 0;
    final pages = () async {
      while (await ports.moveNext()) {
        after++;
        (ports.current as SendPort).send(null);
      }
    }();
    first.send(null);
    await expectLater(reading, throwsStateError);
    expect(after, 0, reason: 'stopped at its next page');
    // Let go: the next unlock opens it.
    EncryptedDatabase.open(file, key).close();
    told.close();
    await pages;
  });

  test('closed while the work goes on after the last page (photos): the '
      'file is let go of then, not once the work is done', () async {
    final key = StorageKey.random();
    final file = File('${dir.path}/after.db');
    final store = EncryptedDatabase.open(file, key)
      ..write((w) => w.put('entry', 'e', '{}'));
    final told = ReceivePort();
    told.listen((go) {
      store.close();
      // Opened again at once: nothing holds the file.
      EncryptedDatabase.open(file, key).close();
      (go as SendPort).send(null);
    });
    try {
      expect(await store.readPaged(_pausingAfterLast(told.sendPort)), 1);
    } finally {
      told.close();
    }
  });

  test('a read that fails lets go of the store, and says why', () async {
    final store = withRows(3);
    await expectLater(store.readPaged(_fails), throwsStateError);
    expect(store.busyApart, isFalse);
    await expectLater(store.readPaged(_fails, tries: 1), throwsStateError);
    expect(store.busyApart, isFalse);
    store.write((w) => w.put('entry', 'x', '{}'));
    store.close();
  });

  test('a page of rows read alongside writes made at once on another '
      'worker is never mixed', () async {
    final store = withRows(3000);
    final reading = store.readPaged(_counted, page: 100);
    // Writes apart while it reads: each a change, so a read that saw one
    // is made again; whatever it answers is one state of the book.
    for (var i = 0; i < 5; i++) {
      await store.writeApart([RowChange.put('entry', 'w$i', '{}')]);
    }
    final (count, read) = await reading;
    expect(read, count);
    expect(count, greaterThanOrEqualTo(3000));
    store.close();
  });

  test('a book opens a page at a time: the shelves of few records whole, '
      'the entries in pages, the last of them read beside', () async {
    final store = open()
      ..write((w) {
        w.put('account', 'a', '{}');
        for (var i = 0; i < 5; i++) {
          w.put('entry', 'e$i', '{}');
        }
        w.put('category', 'c', '{}');
        w.put('entry', 'e5', '{}');
      });
    expect(
      await store.workApart(_opening),
      'a c | 6 | e0 e1 e2 e3 | e4 e5 | 1 8',
    );
    store.close();
  });
}

/// The facts and the ids, page by page.
Future<String> _said(PagedSnapshot s) async {
  final pages = [for (final p in s.pages) p.map((r) => r.id).join(' ')];
  return '${s.revision} ${s.book} ${s.layout} ${s.count}: ${pages.join('|')}';
}

Future<String> _fails(PagedSnapshot s) async {
  s.pages.first;
  throw StateError('sealing failed');
}

/// How many records the read said it held, and how many it read.
Future<(int, int)> _counted(PagedSnapshot s) async =>
    (s.count, s.pages.fold<int>(0, (n, p) => n + p.length));

/// The revision, the count and the ids page by page, the worker waiting
/// on [to] after its first page.
Future<String> Function(PagedSnapshot) _pausingAfterFirst(SendPort to) =>
    (s) async {
      final pages = <String>[];
      for (final page in s.pages) {
        pages.add(page.map((r) => r.id).join(' '));
        if (pages.length == 1) {
          final back = ReceivePort();
          to.send(back.sendPort);
          await back.first;
        }
      }
      return '${s.revision} ${s.count}: ${pages.join('|')}';
    };

/// Reads every page, then hands [to] a port and waits for it: the work
/// after the last page, as a backup's photos are.
Future<int> Function(PagedSnapshot) _pausingAfterLast(SendPort to) =>
    (s) async {
      var rows = 0;
      for (final page in s.pages) {
        rows += page.length;
      }
      final back = ReceivePort();
      to.send(back.sendPort);
      await back.first;
      return rows;
    };

/// What a book's opening reads a page at a time (`ApartStore.pagedOn`),
/// on the worker that opens it.
Future<String> _opening(ApartStore store) async {
  final few = store.rowsBut('entry').map((r) => r.id).join(' ');
  final count = store.countOn('entry');
  final ends = store.ends()!;
  // The last half from e4's place.
  final from = ends.last - 2;
  final head = store.pagedOn('entry', before: from, page: 2);
  final tail = await store.beside(_tailOf(from));
  return '$few | $count | ${head.map((r) => r.id).join(' ')} | $tail | '
      '${ends.first} ${ends.last}';
}

Future<String> Function(ApartStore) _tailOf(int from) =>
    (store) async =>
        store.pagedOn('entry', from: from, page: 2).map((r) => r.id).join(' ');

/// The facts and every record with its body, in order.
Future<String> _bodies(PagedSnapshot s) async =>
    '${s.revision} ${s.count}: '
    '${[for (final p in s.pages) ...p].map((r) => '${r.shelf}/${r.id} ${r.body}').join(', ')}';

/// [_bodies], the worker waiting on [to] after its first page.
Future<String> Function(PagedSnapshot) _bodiesPausing(SendPort to) =>
    (s) async {
      final rows = <String>[];
      for (final page in s.pages) {
        rows.addAll(page.map((r) => '${r.shelf}/${r.id} ${r.body}'));
        if (rows.length == page.length) {
          final back = ReceivePort();
          to.send(back.sendPort);
          await back.first;
        }
      }
      return '${s.revision} ${s.count}: ${rows.join(', ')}';
    };

/// Hands [to] a port after each page and waits for it.
Future<int> Function(PagedSnapshot) _pagesTold(SendPort to) => (s) async {
  var rows = 0;
  for (final page in s.pages) {
    rows += page.length;
    final back = ReceivePort();
    to.send(back.sendPort);
    await back.first;
  }
  return rows;
};

Future<int> _countsEntries(ApartStore store) async => store.countOn('entry');

/// The count it started with, the records read, and how many of them are
/// not as the book was written ([withRows]): a page at a time, slowly,
/// as a backup seals each.
Future<(int, int, int)> _slowly(PagedSnapshot s) async {
  var rows = 0;
  var changed = 0;
  for (final page in s.pages) {
    for (final r in page) {
      rows++;
      if (r.shelf != 'entry' || r.body != '{"n":${r.id.substring(1)}}') {
        changed++;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 3));
  }
  return (s.count, rows, changed);
}

/// Rewrites every record, a hundred at a time in a transaction each,
/// twenty times over, drops some and puts some, one transaction rolled
/// back.
Future<void> _rewriting(ApartStore store) async {
  for (var round = 0; round < 20; round++) {
    for (var from = 0; from < 2000; from += 100) {
      store.writeWith((w) {
        for (var i = from; i < from + 100; i++) {
          w.put('entry', 'e$i', '{"w":$round}');
        }
        w.put('entry', 'new$round-$from', '{}');
        w.drop('entry', 'new$round-$from');
      });
      await Future<void>.delayed(Duration.zero);
    }
    try {
      store.writeWith((w) {
        w.drop('entry', 'e0');
        throw StateError('given up');
      });
    } on StateError {
      // Rolled back.
    }
  }
}
