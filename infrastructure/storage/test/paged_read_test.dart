import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// A paged read (`EncryptedDatabase.readPaged`, WP4-L10, review 144
/// R144-3): the book read a page at a time on a worker, the store not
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

  test('a save while it reads goes in at once; the read is made again and '
      'is the book after it', () async {
    final store = withRows(5);
    final read = await pausing(store, (attempt) {
      // Not held: the save is kept now, not after the read.
      expect(store.busyApart, isFalse);
      if (attempt == 1) store.write((w) => w.put('entry', 'late', '{}'));
    });
    expect(read, '2 6: e0 e1|e2 e3|e4 late (attempt 2)');
    expect(store.count, 6);
    store.close();
  });

  test('a write that does not count for the revision, or that is rolled '
      'back, is a change too', () async {
    final store = withRows(5);
    final read = await pausing(store, (attempt) {
      switch (attempt) {
        case 1:
          store.write((w) => w.put('price', 'p', '{}'), counts: false);
        case 2:
          expect(
            () => store.write((w) {
              w.put('entry', 'gone', '{}');
              throw StateError('given up');
            }),
            throwsStateError,
          );
      }
    }, tries: 4);
    // The price is in, kept at revision 1; the write given up is not.
    expect(read, '1 6: e0 e1|e2 e3|e4 p (attempt 3)');
    store.close();
  });

  test('changed at every try: the last holds the store, and is one state '
      'of the book', () async {
    final store = withRows(5);
    var refused = false;
    final read = await pausing(store, (attempt) {
      if (attempt < 3) {
        store.write((w) => w.put('entry', 'n$attempt', '{}'));
        return;
      }
      expect(store.busyApart, isTrue);
      try {
        store.write((w) => w.put('entry', 'never', '{}'));
      } on StateError {
        refused = true;
      }
    });
    expect(refused, isTrue, reason: 'held while it reads');
    expect(read, '3 7: e0 e1|e2 e3|e4 n1|n2 (attempt 3)');
    // Let go once the last page is read.
    expect(store.busyApart, isFalse);
    store.write((w) => w.put('entry', 'after', '{}'));
    expect(store.count, 8);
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
      'a c | 6 | e0 e1 e2 e3 | e4 e5 | 0',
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

/// What a book's opening reads a page at a time (`ApartStore.pagedOn`,
/// WP4-L10, PRF-04), on the worker that opens it.
Future<String> _opening(ApartStore store) async {
  final few = store.rowsBut('entry').map((r) => r.id).join(' ');
  final count = store.countOn('entry');
  final from = store.placeFromEnd('entry', 2);
  final head = store.pagedOn('entry', before: from, page: 2);
  final tail = await store.beside(_tailOf(from));
  final none = store.placeFromEnd('entry', count + 1);
  return '$few | $count | ${head.map((r) => r.id).join(' ')} | $tail | '
      '$none';
}

Future<String> Function(ApartStore) _tailOf(int from) =>
    (store) async =>
        store.pagedOn('entry', from: from, page: 2).map((r) => r.id).join(' ');
