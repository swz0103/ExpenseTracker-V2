import 'dart:math';

import 'package:core/time/utc_days.dart' show monthEnd;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/export_file.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import '../support/fake_book.dart';

Entry _entry(String id, DateTime day, {String account = 'cash', String? to}) =>
    Entry(
      id: id,
      date: day,
      type: to == null ? EntryType.expense : EntryType.transfer,
      amount: 100,
      account: account,
      to: to,
      category: '飲食日常',
    );

void main() {
  // Today is 2026-10-15.
  final book = FakeBook(
    entries: [
      _entry('a', DateTime.utc(2025, 12, 31)),
      _entry('b', DateTime.utc(2026, 3, 1), to: 'usd'),
      _entry('c', DateTime.utc(2026, 3, 1), account: 'usd'),
      _entry('d', DateTime.utc(2026, 10, 1)),
      _entry('e', DateTime.utc(2026, 12, 2)),
    ],
  );
  List<String> ids(ExportSpan span, {DateTime? from, DateTime? to}) => [
    for (final e in exportEntries(
      book,
      span,
      today: book.today,
      from: from ?? book.today,
      to: to ?? book.today,
    ))
      e.id,
  ];

  test('R101-10: each span counts as many entries as it gathers, for any '
      'days, a month whole or cut at either end', () {
    final random = Random(101);
    for (var round = 0; round < 40; round++) {
      final today = DateTime.utc(
        2026,
        1 + random.nextInt(12),
        1 + random.nextInt(28),
      );
      DateTime anyDay() => DateTime.utc(
        2025 + random.nextInt(3),
        1 + random.nextInt(12),
        1 + random.nextInt(31),
        random.nextInt(24),
      );
      final many = FakeBook(
        today: today,
        entries: [
          for (var i = 0; i < random.nextInt(60); i++) _entry('$i', anyDay()),
        ],
      );
      for (var pick = 0; pick < 10; pick++) {
        final (a, b) = (anyDay(), anyDay());
        // The ends at midnight, or as an hour of their day.
        final from = a.isBefore(b) ? a : b;
        final to = a.isBefore(b) ? b : a;
        for (final span in ExportSpan.values) {
          expect(
            exportCount(many, span, today: today, from: from, to: to),
            exportEntries(many, span, today: today, from: from, to: to).length,
            reason: '$span $from–$to, today $today, round $round',
          );
        }
      }
      // A month whole: from its first day to its last.
      final first = DateTime.utc(today.year, today.month);
      final last = monthEnd(today.year, today.month);
      expect(
        exportCount(
          many,
          ExportSpan.custom,
          today: today,
          from: first,
          to: last,
        ),
        exportEntries(
          many,
          ExportSpan.custom,
          today: today,
          from: first,
          to: last,
        ).length,
      );
    }
  });

  test('review 91, R91-2: 全部 is a copy, not the book\'s live list', () {
    final live = FakeBook(entries: [_entry('a', DateTime.utc(2026, 3, 1))]);
    final all = exportEntries(
      live,
      ExportSpan.all,
      today: live.today,
      from: live.today,
      to: live.today,
    );
    live.entries.add(_entry('b', DateTime.utc(2026, 3, 2)));
    expect([for (final e in all) e.id], ['a']);
  });

  test('全部 is the book\'s months held, read by day without a copy', () {
    final all = exportEntries(
      book,
      ExportSpan.all,
      today: book.today,
      from: book.today,
      to: book.today,
    );
    // Oldest day first, a day's in the order written: what toCsv writes
    // from the entries as written.
    expect([for (final e in all) e.id], ['a', 'b', 'c', 'd', 'e']);
    expect(all.length, 5);
    expect(
      [for (var i = 0; i < all.length; i++) all[i].id],
      ['a', 'b', 'c', 'd', 'e'],
    );
    expect([for (final e in all.sublist(1, 4)) e.id], ['b', 'c', 'd']);
    // Every span of it, across months, as read one by one.
    for (var from = 0; from <= all.length; from++) {
      for (var to = from; to <= all.length; to++) {
        expect(
          [for (final e in all.sublist(from, to)) e.id],
          [for (var i = from; i < to; i++) all[i].id],
        );
      }
    }
    expect(() => all[5], throwsRangeError);
    expect(() => all[0] = all[1], throwsUnsupportedError);
    expect(() => all.length = 0, throwsUnsupportedError);
  });

  test('each span is read from the months it covers, a year whole, '
      '預定 entries too', () {
    expect(ids(ExportSpan.month), ['d']);
    expect(ids(ExportSpan.all), ['a', 'b', 'c', 'd', 'e']);
    // Each day in the order written, as the ledger's month index gives it
    // turned (review 91, R91-6).
    expect(ids(ExportSpan.year), ['b', 'c', 'd', 'e']);
    expect(
      ids(
        ExportSpan.custom,
        from: DateTime.utc(2025, 12, 31),
        to: DateTime.utc(2026, 3, 1),
      ),
      ['a', 'b', 'c'],
    );
    expect(
      ids(
        ExportSpan.custom,
        from: DateTime.utc(2026, 1, 1),
        to: DateTime.utc(2026, 2, 28),
      ),
      isEmpty,
    );
  });

  test('an export takes each account its entries name once, a transfer '
      'its other end too, and writes what toCsv writes', () {
    final entries = book.entries;
    final export = exportOf(book, entries);
    expect(export.accounts.keys, ['cash', 'usd']);
    expect(export.entries, same(entries));
    expect(writeExport(export), toCsv(book.account, entries));
  });
}
