import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:expense_tracker/src/core/ledger/persistence/book_opening.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_rebuild.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

/// A helper worker that cannot be started, as a phone short of memory
/// refuses one.
Never _refused(ApartStore store, int from) =>
    throw IsolateSpawnException('no memory');

/// A helper worker that fails once started.
Future<Never> _failing(ApartStore store, int from) =>
    Future.error(StateError('the worker failed'));

/// Where the helper worker was told to start, and the places of the rows
/// it decoded: what [decodedApart] decodes, told back.
typedef _TailSeen = ({int from, List<int> places});

/// [decodedApart], what it was asked and what it read sent to [to]. At
/// the top level, so the closure carries [to] alone.
DecodeApart _tellingTo(SendPort to) => (store, from) async {
  final tail = await decodedApart(store, from);
  to.send((from: from, places: [for (final r in tail.rows) r.seq]));
  return tail;
};

/// Review 24: the split opening of a large book (`openingWork`), its
/// threshold lowered so ten entries are split, reads the book exactly as
/// it is read in one piece ([decodeBook]), the journal posted from it.
void main() {
  final today = DateTime.utc(2026, 10, 4);
  final expiry = (clock: 1, elapsed: Duration.zero);

  late Directory dir;
  late EncryptedDatabase store;

  String entry(String id, [Map<String, Object?> extra = const {}]) =>
      jsonEncode({
        'id': id,
        'date': '2026-09-04',
        'type': 'expense',
        'amount': 5,
        'account': 'cash',
        'category': '飲食日常',
        ...extra,
      });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('opening-split-');
    store = EncryptedDatabase.open(
      File('${dir.path}/l.db'),
      StorageKey.random(),
    );
    store.write((w) {
      w.put(
        'account',
        'cash',
        jsonEncode({'id': 'cash', 'name': '現金', 'kind': 'cash', 'opening': 0}),
      );
      w.put(
        'category',
        'food',
        jsonEncode({'id': 'food', 'name': '飲食日常', 'icon': 'food', 'color': 1}),
      );
      // Ten entry rows: e0–e4 with one that is not JSON and one a later
      // version wrote, e5–e9 the same, so each half sets rows aside
      // (the last half starts at the middle place, 7: e4).
      for (var i = 0; i < 10; i++) {
        w.put('entry', 'e$i', switch (i) {
          1 || 6 => 'not json',
          3 || 8 => '{"_v":99,${entry('e$i').substring(1)}',
          _ => entry('e$i', {
            'note': i.isEven ? '午餐' : '晚餐',
            'tags': ['家用'],
          }),
        });
      }
      w.put(
        'trash',
        't',
        jsonEncode({'on': '2026-09-20', 'entry': jsonDecode(entry('t'))}),
      );
    });
  });

  tearDown(() {
    store.close();
    dir.deleteSync(recursive: true);
  });

  /// The book opened as the app opens it with the journal kept: sent for
  /// the screens as soon as it is read, then posted.
  Future<(ReadBook, OpenedBook)> open({
    DecodeApart decodeApart = decodedApart,
  }) async {
    final books = ReceivePort();
    try {
      final work = store.workApart(
        openingWork(
          books: books.sendPort,
          today: today,
          expiry: expiry,
          rules: journalRules,
          split: true,
          splitFrom: 4,
          decodeApart: decodeApart,
        ),
      );
      final read = await books.first as ReadBook;
      return (read, await work);
    } finally {
      books.close();
    }
  }

  void expectAsWhole(DecodedBook book) {
    final whole = decodeBook(
      shelvesOf(store.rows()),
      expiry: expiry,
      today: today,
    );
    // e0, e2, e4, e5, e7, e9 read; at rows 3, 5, 7, 8, 10, 12 (the
    // account row 1, the category row 2, the entries from row 3 on).
    expect(book.entries.map((e) => e.id), ['e0', 'e2', 'e4', 'e5', 'e7', 'e9']);
    expect(book.entryPlaces, [3, 5, 7, 8, 10, 12]);
    expect(whole.entries.map((e) => e.id), book.entries.map((e) => e.id));
    expect(whole.entryPlaces, book.entryPlaces);
    // Set aside in row order, both halves.
    const aside = ['entry/e1', 'entry/e3', 'entry/e6', 'entry/e8'];
    expect(book.aside.map((r) => r.key), aside);
    expect(
      [for (final r in book.aside) (r.key, r.reason, r.detail)],
      [for (final r in whole.aside) (r.key, r.reason, r.detail)],
    );
    expect(book.namesOf, whole.namesOf);
    expect(book.namesOf['entry/e9'], isNotNull);
    expect(book.trash.map((t) => t.entry.id), ['t']);
    expect(book.trash.single.order, whole.trash.single.order);
    // Even rows 午餐, odd 晚餐: e0, e2, e4, then e5, e7, e9.
    const notes = ['午餐', '午餐', '午餐', '晚餐', '晚餐', '晚餐'];
    expect(book.entries.map((e) => e.note), notes);
    expect(whole.entries.map((e) => e.note), notes);
    expect(book.entries.expand((e) => e.tags), List.filled(6, '家用'));
  }

  void expectPosted(OpenedBook opened) {
    expect(opened.book, isNull, reason: 'sent before it was posted');
    expect(opened.posted, isNotNull);
    expect(store.journal.mark, (rules: journalRules, revision: store.revision));
    // One intent for each of the six entries read.
    expect(store.journal.intentCount, 6);
  }

  test('a book split in two reads as the whole book, and is posted', () async {
    final (read, opened) = await open();
    expect(read.worked.split, isTrue);
    expect(opened.worked.split, isTrue);
    expect(read.worked.helperFault, isNull);
    expectAsWhole(read.book);
    expectPosted(opened);
  });

  test('a helper worker that cannot start leaves its half decoded on the '
      'opening worker', () async {
    final (read, opened) = await open(decodeApart: _refused);
    expect(read.worked.split, isFalse);
    expect(read.worked.helperFault, 'IsolateSpawnException');
    expectAsWhole(read.book);
    expectPosted(opened);
  });

  test('a helper worker that fails leaves its half decoded on the opening '
      'worker', () async {
    final (read, opened) = await open(decodeApart: _failing);
    expect(read.worked.split, isFalse);
    expect(read.worked.helperFault, startsWith('StateError: '));
    expectAsWhole(read.book);
    expectPosted(opened);
  });

  test('below the threshold, or without split, nothing is split', () async {
    final books = ReceivePort();
    addTearDown(books.close);
    final opened = await store.workApart(
      openingWork(
        books: books.sendPort,
        today: today,
        expiry: expiry,
        rules: null,
        split: true,
        splitFrom: 11,
      ),
    );
    expect(opened.worked.split, isFalse);
    expectAsWhole(opened.book!);
    final unsplit = await store.workApart(
      openingWork(
        books: books.sendPort,
        today: today,
        expiry: expiry,
        rules: null,
        splitFrom: 4,
      ),
    );
    expect(unsplit.worked.split, isFalse);
  });

  group('the place a split opening starts its last half (review 152 '
      'R152-1)', () {
    test('splitPlace is past the first place and at most the last', () {
      expect(splitPlace((first: 1, last: 13)), 7);
      expect(splitPlace((first: 1, last: 2)), 2);
      expect(splitPlace((first: 5, last: 5)), 5);
      expect(splitPlace((first: 3, last: 100003)), 50003);
    });

    /// A store of [rows] at their places, opened split (from four
    /// entries), its helper's start and rows told; the book, and what the
    /// whole book read in one piece gives.
    Future<(DecodedBook, DecodedBook, _TailSeen)> splitOf(
      List<(int, String, String)> rows,
    ) async {
      final other = EncryptedDatabase.open(
        File('${dir.path}/${rows.length}-${rows.first.$1}.db'),
        StorageKey.random(),
      );
      addTearDown(other.close);
      other.write((w) {
        for (final (seq, shelf, id) in rows) {
          w.putAt(shelf, id, switch (shelf) {
            'entry' => entry(id),
            'account' => jsonEncode({
              'id': 'cash',
              'name': '現金',
              'kind': 'cash',
              'opening': 0,
            }),
            _ => jsonEncode({'id': id}),
          }, seq);
        }
      });
      final told = ReceivePort();
      final books = ReceivePort();
      addTearDown(books.close);
      final seen = told.first;
      final opened = await other.workApart(
        openingWork(
          books: books.sendPort,
          today: today,
          expiry: expiry,
          rules: null,
          split: true,
          splitFrom: 4,
          decodeApart: _tellingTo(told.sendPort),
        ),
      );
      final tail = await seen as _TailSeen;
      told.close();
      expect(opened.worked.split, isTrue);
      final whole = decodeBook(
        shelvesOf(other.rows()),
        expiry: expiry,
        today: today,
      );
      return (opened.book!, whole, tail);
    }

    void expectOnce(DecodedBook book, DecodedBook whole, List<int> entries) {
      expect(book.entryPlaces, entries, reason: 'each entry once, in order');
      expect(book.entryPlaces, whole.entryPlaces);
      expect(book.entries.map((e) => e.id), whole.entries.map((e) => e.id));
      expect(book.entries.map((e) => e.id).toSet(), hasLength(entries.length));
    }

    test('entries among the other records: split between them', () async {
      final rows = [
        (1, 'account', 'cash'),
        for (var i = 0; i < 20; i++)
          (2 + i * 2, i.isEven ? 'entry' : 'trash', 'r$i'),
        for (var i = 0; i < 20; i++) (3 + i * 2, 'entry', 'x$i'),
        (60, 'budget', 'b'),
      ];
      final entries = [
        for (final (seq, shelf, _) in rows)
          if (shelf == 'entry') seq,
      ]..sort();
      final (book, whole, tail) = await splitOf(rows);
      expect(tail.from, 31);
      expect(tail.places, [
        for (final p in entries)
          if (p >= 31) p,
      ]);
      expectOnce(book, whole, entries);
    });

    test('the other records after every entry: the last half empty', () async {
      final rows = [
        (1, 'account', 'cash'),
        for (var i = 0; i < 8; i++) (2 + i, 'entry', 'e$i'),
        for (var i = 0; i < 40; i++) (100 + i, 'budget', 'b$i'),
      ];
      final (book, whole, tail) = await splitOf(rows);
      expect(tail.from, 70);
      expect(tail.places, isEmpty);
      expectOnce(book, whole, [for (var i = 0; i < 8; i++) 2 + i]);
    });

    test(
      'the other records before every entry: the first half empty',
      () async {
        final rows = [
          (1, 'account', 'cash'),
          for (var i = 0; i < 40; i++) (2 + i, 'budget', 'b$i'),
          for (var i = 0; i < 8; i++) (90 + i, 'entry', 'e$i'),
        ];
        final (book, whole, tail) = await splitOf(rows);
        expect(tail.from, 49);
        expect(tail.places, [for (var i = 0; i < 8; i++) 90 + i]);
        expectOnce(book, whole, [for (var i = 0; i < 8; i++) 90 + i]);
      },
    );
  });
}
