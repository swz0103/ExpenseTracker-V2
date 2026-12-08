import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:core/time/utc_days.dart' show monthStarts;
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
      reads.tallyBetween(from, today).spending,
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

  test('a kept tally handed out cannot be changed, so no report can '
      'spoil the next one\'s sums (R107-1)', () {
    final book = demoLedger();
    final reads = LedgerReports(book);
    // One month to today: the kept part itself is handed out.
    final kept = reads.tallyBetween(
      DateTime.utc(book.today.year, book.today.month),
      book.today,
    );
    final spending = {...kept.spending};
    expect(() => kept.spending.clear(), throwsUnsupportedError);
    expect(() => kept.weekdays[0] = 0, throwsUnsupportedError);
    expect(() => kept.planned.clear(), throwsUnsupportedError);
    final again = reads.tallyBetween(
      DateTime.utc(book.today.year, book.today.month),
      book.today,
    );
    expect(again, same(kept));
    expect(again.spending, spending);
  });

  test('a span\'s sum is kept while its parts are, and added up again, '
      'the months before the last kept, when one changes', () {
    final book = demoLedger();
    final reads = LedgerReports(book);
    final day = book.today;
    // A year to today, and the same days a year before, cut at both ends.
    final spans = [
      (DateTime.utc(day.year), day),
      (DateTime.utc(day.year - 1, 3, 10), DateTime.utc(day.year - 1, 9, 20)),
    ];
    String said(PeriodTally t) =>
        '${t.income} ${t.expense} ${t.count} ${t.spending.entries.toList()} '
        '${t.weekdays} '
        '${t.merchants.take(5).toList()}';
    // As before any was kept: each month's part worked out anew, in
    // order, and all of them added up (the order of the categories with
    // it, which keeps equal amounts in their places).
    String afresh(DateTime from, DateTime to) => said(
      PeriodTally.sum([
        for (final m in monthStarts(from, to))
          PeriodTally.of([
            for (final e in book.entries.inMonth(m.year, m.month))
              if (!e.date.isBefore(from) && !e.date.isAfter(to)) e,
          ], book.today),
      ]),
    );
    final category = book.categories.forEntries(income: false).first.name;
    var n = 0;
    void save(DateTime on) => book.entryCommands.add(
      Entry(
        id: 'span${n++}',
        date: on,
        type: EntryType.expense,
        amount: 77,
        account: book.accounts.main,
        category: category,
        merchant: '店',
      ),
    );
    for (final on in [
      day,
      DateTime.utc(day.year, 1, 15),
      DateTime.utc(day.year - 1, 3, 10),
      DateTime.utc(day.year - 1, 9, 20),
      day,
    ]) {
      for (final (from, to) in spans) {
        final kept = reads.tallyBetween(from, to);
        expect(reads.tallyBetween(from, to), same(kept), reason: 'kept');
      }
      save(on);
      for (final (from, to) in spans) {
        expect(
          said(reads.tallyBetween(from, to)),
          afresh(from, to),
          reason: 'after a save on $on, $from to $to',
        );
      }
    }
  });
}
