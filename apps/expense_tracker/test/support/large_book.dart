import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';

/// A category name as long as a person may give one, so its rows and
/// chips are laid out with more than the demo's four characters.
const longCategory = '家庭醫療保健與保險費用';

/// The demo ledger with amounts as large as the app takes ([withLarge]),
/// for the layout check: the demo's own figures are four and five digits
/// and never try how wide a figure can grow.
Ledger largeLedger() => withLarge(demoLedger());

/// [ledger] with figures of eight and nine digits (NT$) wherever a page
/// shows one, as a book that large has them:
///
/// - every spending category at tens of millions last month and this
///   month, nearly evenly, so the mosaic of 報表 › 分類 gives each a
///   narrow block, and against last year's few thousands a change of
///   millions of per cent;
/// - every income category likewise, with a salary of nine digits, so
///   the balances, month totals and what is left run to nine digits;
/// - the budgets as many times larger as the spending, so they are near
///   their limits or over, as a real book's are, not millions of per
///   cent over;
/// - a spending under a category with a long name ([longCategory]).
///
/// Each entry stays within the most one entry can be (999,999,999), and
/// this month's spending stays low enough for its forecast to the month's
/// end to stay within nine digits.
Ledger withLarge(Ledger ledger) {
  ledger.categoryCommands.addCategory(
    Category(longCategory, 'other', 0xFF5B8DB8),
  );
  for (final budget in ledger.budgets.all) {
    ledger.budgetCommands.setBudget(budget.category, budget.limit * 9000);
  }
  final today = ledger.today;
  final spend = [
    for (final c in ledger.categories.forEntries(income: false)) c.name,
  ];
  final earn = [
    for (final c in ledger.categories.forEntries(income: true)) c.name,
  ];
  const accounts = ['bank', 'card', 'cash'];
  var serial = 0;
  Entry entry(DateTime date, EntryType type, int amount, String category) =>
      Entry(
        id: 'large-${serial++}',
        date: date,
        type: type,
        amount: amount,
        account: type == EntryType.income
            ? 'bank'
            : accounts[serial % accounts.length],
        category: category,
        note: '大額',
      );
  ledger.entryCommands.addAll([
    for (final (back, day, spent) in [(1, 15, 98765432), (0, 1, 29876543)]) ...[
      for (final (i, name) in spend.indexed)
        entry(
          DateTime.utc(today.year, today.month - back, day),
          EntryType.expense,
          spent - i * 12345,
          name,
        ),
      for (final (i, name) in earn.indexed)
        entry(
          DateTime.utc(today.year, today.month - back, day),
          EntryType.income,
          i == 0 ? 123456789 - back * 2345678 : 87654321 - i * 1234567,
          name,
        ),
    ],
  ]);
  return ledger;
}
