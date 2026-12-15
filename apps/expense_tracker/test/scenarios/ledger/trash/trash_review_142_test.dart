import 'dart:convert';

import 'package:expense_tracker/src/core/ledger/persistence/book_opening.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

const _day = Duration(days: 1);

/// Review 142, LOW-2: the notes of deletions a version before the count
/// wrote (`{'at': ms}`), met in a book whose count passed 30 days.
void main() {
  test('a note with no count is stamped as the book opens and kept its '
      'whole time from then, never dropped at once', () {
    final b6 = jsonEncode({'at': 1765000000000});
    final shelves = shelvesOf([StoredRow(1, 'gone', 'entry/a', b6)]);
    final opened = decodeBook(shelves, expiry: (clock: 7, elapsed: _day * 45));
    final put = opened.expired.single;
    expect((put.shelf, put.id), ('gone', 'entry/a'));
    expect(jsonDecode(put.body!), {
      'at': 1765000000000,
      'clock': 7,
      'counted': (_day * 45).inMilliseconds,
    });
    // Read again as written: kept until 30 days on by the count.
    List<String> dropped(Duration elapsed) => [
      for (final c in decodeBook(
        shelvesOf([StoredRow(1, 'gone', 'entry/a', put.body!)]),
        expiry: (clock: 7, elapsed: elapsed),
      ).expired)
        if (c.body == null) c.id,
    ];
    expect(dropped(_day * 45), isEmpty);
    expect(dropped(_day * 74), isEmpty);
    expect(dropped(_day * 75), ['entry/a']);
  });

  test('a note of the count is not written again', () {
    final ours = jsonEncode({'at': 0, 'clock': 7, 'counted': 0});
    final opened = decodeBook(
      shelvesOf([StoredRow(1, 'gone', 'entry/a', ours)]),
      expiry: (clock: 7, elapsed: _day * 3),
    );
    expect(opened.expired, isEmpty);
  });

  test('review 145 R145-7: a note of the count without its time counted '
      'is stamped anew, never kept for good', () {
    final torn = jsonEncode({'at': 1765000000000, 'clock': 7});
    final opened = decodeBook(
      shelvesOf([StoredRow(1, 'gone', 'entry/a', torn)]),
      expiry: (clock: 7, elapsed: _day * 3),
    );
    final put = opened.expired.single;
    expect(jsonDecode(put.body!), {
      'at': 1765000000000,
      'clock': 7,
      'counted': (_day * 3).inMilliseconds,
    });
    // Then let go 30 days on by the count, as any other.
    final later = decodeBook(
      shelvesOf([StoredRow(1, 'gone', 'entry/a', put.body!)]),
      expiry: (clock: 7, elapsed: _day * 33),
    );
    expect(
      [for (final c in later.expired) (c.id, c.body)],
      [('entry/a', null)],
    );
  });
}
