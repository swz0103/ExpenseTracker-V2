import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/calc/period_tally.dart';

/// The reports module reads the book through LedgerReports: each read is
/// the one service's that decides it, so the module's figures are the
/// app's.
void main() {
  final ledger = demoLedger();
  final reads = LedgerReports(ledger);
  final today = ledger.today;
  final from = DateTime.utc(today.year, today.month);

  test('each read is the ledger service that decides it', () {
    final tally = reads.tallyBetween(from, today);
    final month = PeriodTally.of([
      for (final e in ledger.entries.inMonth(today.year, today.month))
        if (!e.date.isAfter(today)) e,
    ], today);
    expect((tally.income, tally.expense), (month.income, month.expense));
    expect(tally.count, month.count);
    expect(
      reads.totalsBetween(from, today),
      ledger.reportService.totalsBetween(from, today),
    );
    expect(
      reads.spendingBetween(from, today),
      ledger.reportService.spendingBetween(from, today),
    );
    expect(reads.netWorthAt(today), ledger.balanceService.netWorthAt(today));
    expect(
      reads.inMonth(today.year, today.month),
      ledger.entries.inMonth(today.year, today.month),
    );
    expect(reads.monthTotals(today.year, today.month), (
      ledger.reportService.income(today.year, today.month),
      ledger.reportService.expense(today.year, today.month),
    ));
    expect(reads.today, today);
    expect(reads.revision, ledger.revision);
    expect(reads.amountsHidden, ledger.amounts.hidden);
    expect(reads.firstDay, ledger.reportService.firstDay);
    expect(reads.tagStats, ledger.reportService.tagStats);
    expect(reads.hasHoldings, ledger.holdings.all.isNotEmpty);
    final name = ledger.categories.all.first.name;
    final category = reads.category(name);
    expect(category.name, name);
    expect(category.icon, ledger.category(name).icon);
    expect(reads.parentOf(name), ledger.categories.byName(name).parent);
  });

  test('the reads and the book of one ledger are the same made anew, so '
      'a page keeps its report across rebuilds (review 71, 1)', () {
    expect(LedgerReports(ledger), LedgerReports(ledger));
    expect(LedgerReports(ledger).hashCode, LedgerReports(ledger).hashCode);
    expect(LedgerReports(demoLedger()), isNot(LedgerReports(ledger)));
    expect(LedgerBook(ledger), LedgerBook(ledger));
    expect(LedgerBook(ledger).hashCode, LedgerBook(ledger).hashCode);
    expect(LedgerBook(demoLedger()), isNot(LedgerBook(ledger)));
  });
}
