import 'dart:convert';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/book_opening.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

const _day = Duration(days: 1);

/// Review 139: what the trash lets go of, alike as the book opens
/// (`decodeBook`) and as the app is returned to (`Ledger.checkDay`).
void main() {
  final buy = Entry(
    id: 'buy',
    date: DateTime.utc(2026, 9, 20),
    type: EntryType.expense,
    amount: 300,
    account: 'bank',
  );
  final ref = Entry(
    id: 'ref',
    date: DateTime.utc(2026, 9, 21),
    type: EntryType.income,
    amount: 100,
    account: 'bank',
    refundOf: 'buy',
  );

  group('LOW-1: a purchase waits for its refund still in the trash', () {
    // The purchase deleted at the count's start, its refund 29 days on:
    // at 30 days the purchase is due, the refund is not.
    test('returned to the app', () {
      var now = DateTime.utc(2026, 10, 1);
      final count = TrashClock.byDay(() => now);
      final ledger = Ledger(
        today: now,
        clock: () => now,
        trashClock: count,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
        categories: const [],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: const [],
        trash: [
          Trashed(buy, now, since: (clock: count.id, at: Duration.zero)),
          Trashed(ref, now, since: (clock: count.id, at: _day * 29)),
        ],
      );
      List<String> held() => [for (final t in ledger.trash.all) t.entry.id];
      now = DateTime.utc(2026, 10, 31);
      ledger.checkDay();
      // Both kept: the refund has been there a day.
      expect(held(), unorderedEquals(['buy', 'ref']));
      now = DateTime.utc(2026, 11, 28);
      ledger.checkDay();
      expect(held(), unorderedEquals(['buy', 'ref']));
      now = DateTime.utc(2026, 11, 29);
      ledger.checkDay();
      expect(held(), isEmpty);
    });

    test('the book opened', () {
      String row(Entry e, Duration at) => jsonEncode({
        'on': '2026-10-01',
        'entry': {
          'id': e.id,
          'date': '2026-09-20',
          'type': e.type.name,
          'amount': e.amount,
          'account': 'bank',
          'category': '飲食日常',
          'refundOf': ?e.refundOf,
        },
        'clock': 7,
        'at': at.inMilliseconds,
      });
      final shelves = shelvesOf([
        StoredRow(1, 'trash', 'buy', row(buy, Duration.zero)),
        StoredRow(2, 'trash', 'ref', row(ref, _day * 29)),
      ]);
      DecodedBook at(Duration elapsed) =>
          decodeBook(shelves, expiry: (clock: 7, elapsed: elapsed));
      List<String> held(DecodedBook book) => [
        for (final t in book.trash) t.entry.id,
      ];
      expect(held(at(_day * 30)), unorderedEquals(['buy', 'ref']));
      expect(at(_day * 30).expired, isEmpty);
      expect(held(at(_day * 59)), isEmpty);
      expect(at(_day * 59).expiredCounts, isTrue);
    });

    test('a refund due goes on its own; its purchase stays', () {
      final due = dueOfTrash([
        Trashed(buy, DateTime.utc(2026, 10, 1)),
        Trashed(ref, DateTime.utc(2026, 10, 1)),
      ], (t) => t.entry.id == 'ref');
      expect(due, {'ref'});
    });
  });

  test('LOW-4: an entry with no stamp in a book counted past 30 days is '
      'stamped as the book opens, never let go at once', () {
    final body = jsonEncode({
      'on': '2026-10-01',
      'entry': {
        'id': 'old',
        'date': '2026-09-20',
        'type': 'expense',
        'amount': 5,
        'account': 'bank',
        'category': '飲食日常',
      },
      '_v': 2,
    });
    final shelves = shelvesOf([StoredRow(4, 'trash', 'old', body)]);
    final book = decodeBook(shelves, expiry: (clock: 7, elapsed: _day * 40));
    expect(book.trash.single.since, (clock: 7, at: _day * 40));
    expect(book.expiredCounts, isFalse);
    // Its row written again, stamped, all else as it was.
    final put = book.expired.single;
    expect((put.shelf, put.id, put.seq), ('trash', 'old', null));
    expect(jsonDecode(put.body!), {
      ...jsonDecode(body) as Map<String, Object?>,
      'clock': 7,
      'at': (_day * 40).inMilliseconds,
    });
  });

  test('LOW-2: a note of a deletion goes by the count, not the clock', () {
    String note(int at, [Map<String, int> count = const {}]) =>
        jsonEncode({'at': at, ...count});
    // Written under the count at 10 days; the phone's clock a year on.
    final ours = note(0, {'clock': 7, 'counted': (_day * 10).inMilliseconds});
    final shelves = shelvesOf([
      StoredRow(1, 'gone', 'entry/a', ours),
      // Of another count, or of none: written before this one began.
      StoredRow(2, 'gone', 'entry/b', note(0, {'clock': 8, 'counted': 0})),
      StoredRow(3, 'gone', 'entry/c', note(0)),
      StoredRow(4, 'gone', 'entry/d', 'not json'),
    ]);
    List<String> dropped(Duration elapsed) => [
      for (final c in decodeBook(
        shelves,
        expiry: (clock: 7, elapsed: elapsed),
      ).expired)
        if (c.body == null) c.id,
    ];
    expect(dropped(_day * 29), isEmpty);
    // Of another count, or of none, stamped anew (review 142, LOW-2).
    expect(dropped(_day * 30), isEmpty);
    expect(dropped(_day * 40), ['entry/a']);
  });
}
