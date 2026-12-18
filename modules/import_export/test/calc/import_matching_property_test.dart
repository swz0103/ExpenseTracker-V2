import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

/// The import's matching (review 105), against random books and files,
/// signed and plain: whatever the lines and their order,
/// - no entry of the book is any two lines: lines left out as in the
///   book are never more than the book's entries the same as them;
/// - no refund without a 退款對象 takes back spending booked from a
///   positive 支出 (marked 改記支出);
/// - the app's own export read back into its book adds nothing, and a
///   file read into an empty book, then again, adds nothing the second
///   time.
void main() {
  const shops = ['別家', '全聯'];
  const amounts = [30, 80, 120];

  for (var seed = 0; seed < 150; seed++) {
    test('random book and file ($seed)', () {
      final r = Random(seed);
      T pick<T>(List<T> xs) => xs[r.nextInt(xs.length)];
      final day = r.nextInt(3) + 1;
      final entries = <Entry>[];
      for (var i = 0; i < r.nextInt(6); i++) {
        entries.add(
          Entry(
            id: 'b$i',
            date: DateTime.utc(2026, 10, day + r.nextInt(2)),
            type: EntryType.expense,
            amount: pick(amounts),
            account: 'cash',
            category: '飲食日常',
            merchant: pick(shops),
            mark: r.nextInt(3) == 0 ? EntryMark.readAsSpending : null,
          ),
        );
      }
      // Now and then a refund of one of them, in full.
      if (entries.isNotEmpty && r.nextBool()) {
        final of = pick(entries);
        entries.add(
          Entry(
            id: 'r${of.id}',
            date: of.date,
            type: EntryType.income,
            amount: of.amount,
            account: 'cash',
            category: '飲食日常',
            refundOf: of.id,
          ),
        );
      }
      final lines = [
        for (var i = 0; i < 1 + r.nextInt(6); i++)
          '2026-10-0${day + r.nextInt(2)},支出,'
              '${r.nextInt(3) == 0 ? '' : '-'}${pick(amounts)},現金,飲食日常,'
              '${pick(shops)}',
      ];
      final text = '日期,類型,金額,帳戶,分類,商家\n${lines.join('\n')}\n';
      final signs = pick([SpendingSigns.signed, SpendingSigns.plain, null]);
      final book = FakeBook(entries: entries);
      final found = importCsv(book, text, fallback: 'cash', signs: signs);
      final reason = 'seed $seed\n$text';

      // No entry of the book is two lines.
      final inBook = found.problems
          .where((p) => p.endsWith(ImportLineWords.inBook))
          .length;
      expect(inBook, lessThanOrEqualTo(entries.length), reason: reason);
      // Per amount and day: lines in the book never outnumber the book's.
      for (final amount in amounts) {
        for (var d = day; d < day + 2; d++) {
          final held = entries
              .where((e) => e.amount == amount && e.date.day == d)
              .length;
          final skipped = [
            for (final (i, l) in lines.indexed)
              if (l.startsWith('2026-10-0$d,支出,') && l.contains(',$amount,') ||
                  l.contains(',-$amount,') && l.startsWith('2026-10-0$d,'))
                if (found.problems.contains(
                  ImportLineWords.skipped(i + 2, ImportLineWords.inBook),
                ))
                  i,
          ].length;
          expect(skipped, lessThanOrEqualTo(held), reason: reason);
        }
      }
      // No refund takes back spending booked from a positive 支出.
      final byId = {for (final e in entries) e.id: e};
      for (final e in found.entries) {
        final of = byId[e.refundOf];
        if (of == null) continue;
        expect(of.mark, isNot(EntryMark.readAsSpending), reason: reason);
      }

      // Read into an empty book, kept, then read again: nothing new.
      final empty = FakeBook();
      final first = importCsv(empty, text, fallback: 'cash', signs: signs);
      empty.entries.addAll(first.entries);
      final again = importCsv(empty, text, fallback: 'cash', signs: signs);
      expect(again.entries, isEmpty, reason: reason);

      // The book's own export, read back into it: nothing new.
      final own = toCsv(book.account, book.entries);
      final back = importCsv(book, own, fallback: 'cash');
      expect(back.entries, isEmpty, reason: '$reason\n$own');
      expect(back.skipped, entries.length, reason: '$reason\n$own');
    });
  }
}
