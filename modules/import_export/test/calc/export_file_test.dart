import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/calc/export_file.dart';
import 'package:ledger_import_export/calc/import_file.dart';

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
