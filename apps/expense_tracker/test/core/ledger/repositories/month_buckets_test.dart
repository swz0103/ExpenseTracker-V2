import 'dart:math';

import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/repositories/entry_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/month_buckets.dart';
import 'package:core/time/month_arithmetic.dart';
import 'package:flutter_test/flutter_test.dart';

/// The month index as it was first worked out: grouped by
/// month and sorted newest date first, the later in [written] first
/// within one date. The oracle the buckets are held to.
Map<int, List<Entry>> _sortedAsBefore(List<Entry> written) {
  final groups = <int, List<(int, Entry)>>{};
  for (final (i, e) in written.indexed) {
    (groups[monthIndex(e.date.year, e.date.month)] ??= []).add((i, e));
  }
  return {
    for (final MapEntry(key: month, value: found) in groups.entries)
      month: [
        for (final (_, e)
            in found..sort((a, b) {
              final byDate = b.$2.date.compareTo(a.$2.date);
              return byDate != 0 ? byDate : b.$1.compareTo(a.$1);
            }))
          e,
      ],
  };
}

/// A book of [count] entries over about three years, written mostly in
/// date order with [late] of them dated back (補記), several on a day, a
/// few months left empty; with [odd], some dates not at midnight UTC.
List<Entry> _book(Random r, int count, {double late = 0.05, bool odd = false}) {
  final start = DateTime.utc(2023, 11, 20);
  return [
    for (var i = 0; i < count; i++)
      Entry(
        id: 'e$i',
        date: () {
          var days = i * 1100 ~/ count;
          if (r.nextDouble() < late) days -= r.nextInt(90);
          // A gap: no entry from day 200 to day 260.
          if (days > 200 && days < 260) days = 200;
          final day = start.add(Duration(days: days));
          if (!odd || r.nextInt(10) != 0) return day;
          return r.nextBool()
              ? day.add(Duration(hours: r.nextInt(24)))
              : DateTime(day.year, day.month, day.day);
        }(),
        type: EntryType.expense,
        amount: 1 + r.nextInt(900),
        account: 'a',
      ),
  ];
}

void _expectSame(Map<int, List<Entry>> got, Map<int, List<Entry>> want) {
  expect(got.keys.toSet(), want.keys.toSet());
  for (final MapEntry(key: month, value: entries) in want.entries) {
    final mine = got[month]!;
    expect(mine.length, entries.length, reason: 'month $month');
    for (var k = 0; k < entries.length; k++) {
      expect(identical(mine[k], entries[k]), isTrue, reason: '$month #$k');
    }
  }
}

void main() {
  test('by day, each month is in the very order the sort gave', () {
    for (var seed = 0; seed < 40; seed++) {
      final r = Random(seed);
      final book = _book(r, 1 + r.nextInt(3000), late: r.nextDouble() / 5);
      _expectSame(monthsNewestFirst(book), _sortedAsBefore(book));
    }
  });

  test('a month with a date not at midnight UTC is sorted as before', () {
    for (var seed = 0; seed < 20; seed++) {
      final r = Random(100 + seed);
      final book = _book(r, 1 + r.nextInt(2000), odd: true);
      _expectSame(monthsNewestFirst(book), _sortedAsBefore(book));
    }
  });

  test('the same day many times, across a year, and no entry at all', () {
    final book = [
      for (var i = 0; i < 50; i++)
        Entry(
          id: 's$i',
          date: DateTime.utc(2025 + i % 2, i.isEven ? 12 : 1, 31 - i % 3),
          type: EntryType.expense,
          amount: 1,
          account: 'a',
        ),
    ];
    _expectSame(monthsNewestFirst(book), _sortedAsBefore(book));
    expect(monthsNewestFirst(const []), isEmpty);
  });

  test('each date is read once', () {
    final book = _book(Random(7), 5000);
    EntryReads.reset();
    monthsNewestFirst(book);
    expect(EntryReads.count, book.length);
  });

  test('the first day, read from the month index, is the earliest', () {
    for (var seed = 0; seed < 20; seed++) {
      final r = Random(200 + seed);
      final book = _book(r, 1 + r.nextInt(2000), odd: seed.isOdd);
      final earliest = book
          .map((e) => e.date)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      expect(EntryRepository(book).firstDate, earliest);
    }
  });

  test('過往投資 is in no month: kept apart, newest day first too', () {
    Entry of(String id, int month, {String account = 'bank'}) => Entry(
      id: id,
      date: DateTime.utc(2026, month, 3),
      type: EntryType.buy,
      amount: 1,
      account: account,
    );
    final months = monthsNewestFirst([
      of('a', 3),
      of('p', 2, account: pastInvestmentsId),
      of('q', 5, account: pastInvestmentsId),
      of('r', 5, account: pastInvestmentsId),
    ]);
    expect(months.keys, unorderedEquals([monthIndex(2026, 3), pastMonth]));
    expect(months[pastMonth]!.map((e) => e.id), ['r', 'q', 'p']);
    expect(monthOf(of('a', 3)), monthIndex(2026, 3));
  });
}
