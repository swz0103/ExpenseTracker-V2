/// R86-1: an export of a big book does not hold the screen still: the
/// sheet takes the entries and their accounts from the book (exportOf)
/// and the CSV is written on a worker isolate (writeApart). Measured as
/// the longest the isolate is held, against the same file written at
/// once as before (toCsv on the screen's isolate), so it holds on any
/// machine, judged on the median of interleaved pairs the host did not
/// stall (held.dart, `shareOf`, its witness and CI=1 as the import gate's);
/// the limit is the one the batch writes keep (batch_write_gate_test.dart,
/// 0.045).
@Tags(['timing'])
library;

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/import_export/model/ledger_imports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/calc/export_file.dart';
import 'package:ledger_import_export/calc/import_file.dart' show toCsv;

import '../support/held.dart';
import '../support/timing_gate.dart';

void main() {
  const limit = 0.045;

  test('全部 of 100,000 entries written apart holds the screen under 4.5% '
      'of the file written at once', () async {
    // The demo book with 100,000 entries more over three years, a
    // transfer every tenth, a split every seventh: made before the clock
    // runs, so only the export is timed.
    final ledger = demoLedger();
    final today = ledger.today;
    final accounts = [
      for (final a in ledger.accounts.all)
        if (!a.kind.isDebt && !a.foreign) a.id,
    ];
    final spending = [
      for (final c in ledger.categories.forEntries(income: false)) c.name,
    ];
    ledger.entryCommands.addAll([
      for (var i = 0; i < 100000; i++)
        if (i % 10 == 0)
          Entry(
            id: 'x$i',
            date: today.subtract(Duration(days: i * 1095 ~/ 100000)),
            type: EntryType.transfer,
            amount: 100 + i % 700,
            account: accounts[i % accounts.length],
            to: accounts[(i + 1) % accounts.length],
            category: '',
            note: '轉帳 $i',
          )
        else
          Entry(
            id: 'x$i',
            date: today.subtract(Duration(days: i * 1095 ~/ 100000)),
            type: EntryType.expense,
            amount: 40 + i * 37 % 900,
            account: accounts[i % accounts.length],
            category: spending[i % spending.length],
            parts: i % 7 == 0
                ? [(spending[0], 20), (spending[1], 20 + i * 37 % 900)]
                : const [],
            merchant: '店${i % 300}',
            note: '第 $i 筆',
            tags: i % 9 == 0 ? const ['家用'] : const [],
          ),
    ]);
    final book = importBookOf(ledger);
    expect(book.entries.length, greaterThan(100000));
    await timingGate(
      'export_block',
      () => shareOf(
        apart: () => timeHeld(() {
          final entries = exportEntries(
            book,
            ExportSpan.all,
            today: today,
            from: today,
            to: today,
          );
          return writeApart(exportOf(book, entries));
        }),
        whole: () => timeHeld(() async => toCsv(book.account, book.entries)),
        limit: limit,
      ),
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}
