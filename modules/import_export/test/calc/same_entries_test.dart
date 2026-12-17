import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_lines.dart';
import 'package:ledger_import_export/src/calc/same_entries.dart';

import '../support/fake_book.dart';

/// [SameEntries] against the month walk it stands for (review 155,
/// R155-5): for any book and key, the entries it hands are the month's
/// the same as the key, in the month's order, so the first or last of
/// them not yet claimed is the one the walk stopped at; each month's keys
/// are made once.
void main() {
  for (var seed = 0; seed < 200; seed++) {
    test('random book ($seed): the month walk, the same ones in order', () {
      final r = Random(seed);
      DateTime day() => DateTime.utc(2026, 8 + r.nextInt(3), 1 + r.nextInt(3));
      final entries = [
        for (var i = 0; i < r.nextInt(40); i++)
          Entry(
            id: 'e$i',
            date: day(),
            type: r.nextBool() ? EntryType.expense : EntryType.income,
            amount: 10 * (1 + r.nextInt(3)),
            account: r.nextBool() ? 'cash' : 'card',
            category: '飲食日常',
            note: r.nextBool() ? '' : '午餐',
          ),
      ];
      final book = FakeBook(entries: entries);
      final same = SameEntries(book.inMonth);
      final claimed = <String>{};
      for (var look = 0; look < 60; look++) {
        final probe = entries.isNotEmpty && r.nextBool()
            ? entries[r.nextInt(entries.length)]
            : Entry(
                id: '',
                date: day(),
                type: EntryType.expense,
                amount: 10 * (1 + r.nextInt(3)),
                account: 'cash',
              );
        final key = sameEntryKey(probe);
        final walked = [
          for (final e in book.inMonth(probe.date.year, probe.date.month))
            if (sameEntryKey(e) == key) e,
        ];
        expect(same.of(probe.date, key), walked);
        // The first not yet claimed, either way along, is the walk's.
        final ahead = same.of(probe.date, key).reversed;
        final first = ahead.where((e) => !claimed.contains(e.id)).firstOrNull;
        expect(
          first,
          walked.reversed.where((e) => !claimed.contains(e.id)).firstOrNull,
        );
        if (first != null) claimed.add(first.id);
      }
    });
  }

  test('each month is indexed once, when first looked in', () {
    final book = FakeBook(
      entries: [
        for (var i = 0; i < 30; i++)
          Entry(
            id: 'e$i',
            date: DateTime.utc(2026, 9 + i % 2, 1 + i % 5),
            type: EntryType.expense,
            amount: 10,
            account: 'cash',
          ),
      ],
    );
    final same = SameEntries(book.inMonth);
    final before = sameEntryKeysMade;
    final key = sameEntryKey(book.entries.first);
    for (var i = 0; i < 10; i++) {
      same.of(DateTime.utc(2026, 9, 1), key);
    }
    expect(sameEntryKeysMade - before, 1 + 15, reason: 'September, once');
    same.of(DateTime.utc(2026, 10, 2), key);
    same.of(DateTime.utc(2026, 11, 2), key);
    expect(sameEntryKeysMade - before, 1 + 15 + 15);
    expect(same.of(DateTime.utc(2026, 11, 2), key), isEmpty);
  });
}
