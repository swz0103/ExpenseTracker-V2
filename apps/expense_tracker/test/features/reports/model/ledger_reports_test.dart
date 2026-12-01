import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/features/reports/model/ledger_reports.dart';
import 'package:flutter_test/flutter_test.dart';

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
    final app = ledger.reportService.tallyBetween(from, today);
    expect((tally.income, tally.expense), (app.income, app.expense));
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
}
