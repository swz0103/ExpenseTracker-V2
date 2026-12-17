@Tags(['timing'])
library;

import 'dart:io';

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:ledger_reports/testing.dart';
import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/held.dart';
import '../support/timing_gate.dart';

/// Review 45 3: the year's report after a save costs about what a
/// month's does, on a book of 30,000 entries more than the demo book over
/// three years (about 10,000 in the year): it adds up the month tallies
/// the report service keeps, working out again only the month the save
/// touched. Before, it tallied every entry of the year again (61 ms
/// against 6 ms for the month, about ten times). The least of [gateTries]
/// runs, as a ratio; with `BENCH=1` the figures are printed.
void main() {
  final bench = Platform.environment['BENCH'] != null;

  Ledger book(int size) {
    final ledger = demoLedger();
    final today = ledger.today;
    final spend = [
      for (final c in ledger.categories.forEntries(income: false)) c.name,
    ];
    ledger.entryCommands.addAll([
      for (var i = 0; i < size; i++)
        Entry(
          id: 'y$i',
          date: today.subtract(Duration(days: (size - i) * 1095 ~/ size)),
          type: EntryType.expense,
          amount: 40 + i * 37 % 900,
          account: ledger.accounts.main,
          category: spend[i % spend.length],
          merchant: '店${i % 300}',
        ),
    ]);
    return ledger;
  }

  test('a year report after a save costs about a month report', () async {
    final ledger = book(30000);
    var serial = 0;
    void save() => ledger.entryCommands.add(
      Entry(
        id: 'gate${serial++}',
        date: ledger.today,
        type: EntryType.expense,
        amount: 50,
        account: ledger.accounts.main,
        category: ledger.categories.forEntries(income: false).first.name,
      ),
    );
    Future<int> after(ReportSpan span) async {
      final period = ReportPeriod.of(span, ledger.today);
      reportOf(LedgerReports(ledger), period, ledger.today);
      save();
      final watch = Stopwatch()..start();
      reportOf(LedgerReports(ledger), period, ledger.today);
      return watch.elapsedMicroseconds;
    }

    // Warmed once each, then the least of the runs.
    await after(ReportSpan.year);
    await after(ReportSpan.month);
    await timingGate('year_report', () async {
      final year = await leastOf(gateTries, () => after(ReportSpan.year));
      final month = await leastOf(gateTries, () => after(ReportSpan.month));
      if (bench) {
        // ignore: avoid_print
        print('year $year µs, month $month µs');
      }
      return Bounded({
        // 5, not 4: on CI's runners the ratio is 3.4–3.5 and reached 4.1
        // twice in one run (2026-12-17) with no change to the code; the
        // year tallied again from its entries is about ten times.
        'a year report ($year µs) of a month report ($month µs)': Bound.under(
          year / month,
          5,
        ),
      });
    });
  }, timeout: const Timeout(Duration(minutes: 5)));
}
