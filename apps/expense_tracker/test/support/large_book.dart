import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/repositories/holding_repository.dart'
    show HoldingRepository;

/// A category name as long as a person may give one, so its rows and
/// chips are laid out with more than the demo's four characters.
const longCategory = '家庭醫療保健與保險費用';

/// A note with a figure at the end of a web address: only 12345 is kept
/// on one line, not the whole address, which shrank the title to a fifth
/// with large text (review 140, R140-1).
const orderNote = '訂單 https://shop.example.com/orders/12345';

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
/// - a spending under a category with a long name ([longCategory]);
/// - a spending whose note is a web address that ends in an order
///   number ([orderNote]), as a card statement's import has, so a
///   record's title is laid out with a figure inside a long token
///   (review 140, R140-1); and the same note again today, so 總覽's
///   card of today's records lays out a title on many lines with large
///   text (review 140);
/// - holdings of tens of millions, their day's moves of six and seven
///   digits up and down ([_largeMoves]), so 總覽's 投資行情 lays out
///   ▼ 1,235,000 in its column (review 143 MED-2).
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
  Entry entry(
    DateTime date,
    EntryType type,
    int amount,
    String category, {
    String note = '大額',
  }) => Entry(
    id: 'large-${serial++}',
    date: date,
    type: type,
    amount: amount,
    account: type == EntryType.income
        ? 'bank'
        : accounts[serial % accounts.length],
    category: category,
    note: note,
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
    // Last, so the entries above keep their accounts: two days back, in
    // 紀錄's list near its top, and today, among 總覽's cards of the day.
    for (final back in [2, 0])
      entry(
        DateTime.utc(today.year, today.month, today.day - back),
        EntryType.expense,
        1250,
        spend.first,
        note: orderNote,
      ),
  ]);
  _largeMoves(ledger);
  return ledger;
}

/// Shares of the demo's stocks bought before the last close, as many as
/// a large book holds, and the close's moves: 台積電 down and 元大台灣50
/// up by seven digits, 國泰永續高股息 up by six.
void _largeMoves(Ledger ledger) {
  final market = ledger.marketData;
  final bought = market.quotedOn!.subtract(const Duration(days: 14));
  ledger.entryCommands.addAll([
    for (final (code, shares, price) in [
      ('2330', 19800, 1050),
      ('0050', 300000, 58),
      ('00878', 400000, 22),
    ])
      Entry(
        id: 'large-buy-$code',
        date: bought,
        type: EntryType.buy,
        amount: shares * price,
        account: 'bank',
        category: '',
        holding: code,
        shares: shares,
      ),
  ]);
  ledger.holdingCommands.setMarket(
    holdings: (ledger.holdings as HoldingRepository).start,
    moves: const {'2330': -61.75, '0050': 4.15, '00878': 0.55},
    rates: market.rates,
    sellRates: market.sellRates,
    quotedOn: market.quotedOn,
    quoteDays: market.quoteDays,
    history: market.history,
  );
}
