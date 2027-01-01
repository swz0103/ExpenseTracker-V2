import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';

/// The day the trade books below are read on.
final tradeBookToday = DateTime.utc(2026, 10, 4);

/// A book of [size] entries (100,000 unless given), 3,000 of them trades
/// of twenty stocks (1101 to 1120) over three years: a buy of 1,000
/// shares every 10 days and a sale of 500 every 20, the rest spending.
/// What the trade gates check sales against. With [lots], each stock has
/// that many buys rather than 100: a book of few trades among many
/// entries. With [recurring], that many monthly items, each booked every
/// month of the three years up to the last (this month's still to book),
/// those bookings among the [size]. With [ahead], a buy dated on each of
/// that many days after today, as an old book could date them,
/// among the [size] too. With [clock], the ledger's day is
/// read from it, so a test can turn it. With [budgets], the book keeps
/// them. With [foreign], that many of the spending entries are paid from
/// a US\$ account with no worth at home given: each a record 待檢查紀錄
/// lists, as an old foreign book keeps thousands.
Ledger tradeBook({
  int size = 100000,
  int lots = 100,
  int recurring = 0,
  int ahead = 0,
  DateTime Function()? clock,
  List<Budget> budgets = const [],
  int foreign = 0,
}) {
  final today = tradeBookToday;
  final r = Random(7);
  final entries = <Entry>[];
  final items = [
    for (var k = 0; k < recurring; k++)
      Recurring(
        id: 'r$k',
        name: '定期$k',
        amount: 100 + k,
        day: 1 + (k * 5) % 28,
        unit: RepeatUnit.month,
        account: 'bank',
        category: '居家',
        start: DateTime.utc(today.year - 3, today.month),
      ),
  ];
  for (var d = 1; d <= ahead; d++) {
    entries.add(
      Entry(
        id: 'a$d',
        date: today.add(Duration(days: d)),
        type: EntryType.buy,
        amount: 1000,
        account: 'bank',
        holding: '${1101 + d % 20}',
        shares: 10,
      ),
    );
  }
  for (final item in items) {
    for (var m = 36; m >= 1; m--) {
      entries.add(
        Entry(
          id: '${item.id}-$m',
          date: DateTime.utc(today.year, today.month - m, item.day),
          type: EntryType.expense,
          amount: item.amount,
          account: 'bank',
          category: '居家',
          recurring: item.id,
        ),
      );
    }
  }
  for (var s = 0; s < 20; s++) {
    for (var k = 0; k < lots; k++) {
      final date = today.subtract(Duration(days: 1000 - k * 10 - s % 7));
      entries.add(
        Entry(
          id: 'b$s-$k',
          date: date,
          type: EntryType.buy,
          amount: 50000,
          account: 'bank',
          holding: '${1101 + s}',
          shares: 1000,
        ),
      );
      if (k.isOdd) {
        entries.add(
          Entry(
            id: 's$s-$k',
            date: date.add(const Duration(days: 1)),
            type: EntryType.sell,
            amount: 30000,
            account: 'bank',
            holding: '${1101 + s}',
            shares: 500,
          ),
        );
      }
    }
  }
  final spending = entries.length;
  for (var i = spending; i < size; i++) {
    entries.add(
      Entry(
        id: 'e$i',
        date: today.subtract(Duration(days: r.nextInt(1000))),
        type: EntryType.expense,
        amount: 30 + r.nextInt(2000),
        account: i - spending < foreign ? 'usd' : 'bank',
        category: '飲食',
      ),
    );
  }
  return Ledger(
    today: today,
    clock: clock,
    accounts: [
      const Account('bank', '銀行', AccountKind.bank, 0),
      if (foreign > 0)
        const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
    ],
    categories: [
      Category('飲食', 'food', 0xFF5C9A83),
      Category('居家', 'home', 0xFF5B8DB0),
    ],
    entries: entries,
    holdings: const [],
    budgets: budgets,
    recurring: items,
  );
}

/// Whether [extra] can join [ledger]'s entries in place of [replacing],
/// worked out as `EntryValidator.holdsWith` once did: the whole
/// book replayed with the change. What the trade gates measure against.
bool wholeBookHolds(Ledger ledger, List<Entry> extra, {Entry? replacing}) =>
    ledger.holdings.holdsWith([
      for (final e in ledger.entries.all)
        if (replacing == null || e.id != replacing.id) e,
      ...extra,
    ]);
