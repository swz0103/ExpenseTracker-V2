import 'dart:io';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/time/month_arithmetic.dart' show monthIndex;
import 'package:core/time/utc_days.dart';

import '../../core/ledger/ledger.dart';
import '../../core/ledger/persistence/ledger_data_source.dart';
import '../../core/ledger/persistence/sql_ledger_data_source.dart';
import '../../core/messages/demo_messages.dart';
import '../../core/platform/startup_state.dart';
import '../production_startup.dart';
import 'seed.dart';
import 'seed_lottery.dart';

/// Gives the test app a book to look at: in a [folder] with no
/// ledger yet, one is made as the app makes it (encrypted, without a
/// password) and the preview's made-up book ([previewLedger]), brought to
/// today, is kept in it. A ledger already there is left as it is.
Future<void> makeSampleBook(Directory folder) async {
  final startup = productionStartup(folder);
  try {
    if (startup.state is! NeedsSetup) return;
    await startup.setUpWithoutPassword();
    if (startup.state case Ready(:final vault)) {
      final kept = SqlLedgerDataSource(vault.store);
      final fresh = await kept.load();
      await kept.keep(sampleRecords(fresh.today, instead: fresh.accounts.all));
      await kept.journalLetGo;
    }
    // Nothing in it is anyone's, so its recovery code is not shown.
    if (startup.takeRecoveryCode() case final code?) {
      await startup.recoverySeen(code);
    }
  } finally {
    startup
      ..lock()
      ..dispose();
  }
}

/// The preview's book as if [today] were its day: every date moved by the
/// same whole months, so rent stays on the 1st, and none after [today];
/// the days of this month since then with a few spendings each. Its
/// accounts come [instead] of those a new book starts with.
WriteBatch sampleRecords(DateTime today, {List<Account> instead = const []}) {
  final book = previewLedger();
  final to = _Moved(today);
  // What was held from the start is bought here: a kept book works its
  // holdings out from its trades alone.
  final paid = demoHoldings.fold(0, (sum, h) => sum + h.cost);
  // Exception to as-of-today: the whole book is copied, not counted.
  final entries = book.entries.all;
  final first = entries
      .map((e) => e.date)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  final accounts = [
    for (final a in book.accounts.all)
      a.id == _bank ? a.copyWith(opening: a.opening + paid) : a,
  ];
  return WriteBatch(
    accounts: accounts,
    loans: {for (final a in accounts) a.id: ?book.loanOf(a.id)},
    entries: [
      for (final h in demoHoldings)
        Entry(
          id: 'sample-buy-${h.code}',
          date: to.day(first),
          type: EntryType.buy,
          amount: h.cost,
          account: _bank,
          holding: h.code,
          shares: h.shares,
        ),
      for (final e in entries) to.entry(e),
      ..._since(today),
    ],
    budgets: [...book.budgets.all, const Budget(allInvesting, 20000)],
    recurring: [for (final r in book.recurring.all) to.recurring(r)],
    goals: [for (final g in book.goals.all) to.goal(g)],
    captures: [for (final c in book.captures.all) to.capture(c)],
    dropped: [for (final a in instead) (Collection.account, a.id)],
  );
}

/// The demo book's accounts its everyday spending is paid from.
const _bank = 'bank';
const _cash = 'cash';
const _card = 'card';

/// Two spendings a day of [today]'s month after the demo's own day, in
/// turn those of its invoice mail: small ones in cash, others by card.
List<Entry> _since(DateTime today) {
  const bought = DemoInvoiceMailWords.bought;
  const under = [
    starterFood,
    starterFood,
    starterShopping,
    starterFood,
    starterTravel,
    starterHome,
    starterFood,
    starterHome,
    starterFood,
  ];
  return [
    for (var day = demoDay.day + 1; day <= today.day; day++)
      for (final n in [day * 2, day * 2 + 1])
        if (bought[n % bought.length] case (_, final shop, final sum, final it))
          Entry(
            id: 'sample-day-$n',
            date: DateTime.utc(today.year, today.month, day),
            type: EntryType.expense,
            amount: sum,
            account: sum < 150 ? _cash : _card,
            category: under[n % bought.length],
            note: it,
            merchant: shop,
          ),
  ];
}

/// The demo book's records as if [today] were its day.
final class _Moved {
  _Moved(this.today)
    : _months =
          monthIndex(today.year, today.month) -
          monthIndex(demoDay.year, demoDay.month);

  final DateTime today;
  final int _months;

  /// [then], a day of a plan, which may lie ahead.
  DateTime planned(DateTime then) => monthsAfter(then, _months);

  /// [then], a day something was done: never after [today].
  DateTime day(DateTime then) {
    final moved = planned(then);
    return moved.isAfter(today) ? today : moved;
  }

  Entry entry(Entry e) => Entry(
    id: e.id,
    date: day(e.date),
    type: e.type,
    amount: e.amount,
    account: e.account,
    category: e.category,
    note: DemoMonthWords.moved(e.note, planned(e.date).month),
    to: e.to,
    holding: e.holding,
    shares: e.shares,
    recurring: e.recurring,
    merchant: e.merchant,
    tags: e.tags,
    fee: e.fee,
    installments: e.installments,
    mark: e.mark,
  );

  Recurring recurring(Recurring r) => Recurring(
    id: r.id,
    name: r.name,
    amount: r.amount,
    day: r.day,
    account: r.account,
    category: r.category,
    unit: r.unit,
    start: switch (r.start) {
      final start? => planned(start),
      null => null,
    },
  );

  Goal goal(Goal g) => Goal(
    id: g.id,
    name: g.name,
    icon: g.icon,
    color: g.color,
    target: g.target,
    since: planned(g.since),
    due: switch (g.due) {
      final due? => planned(due),
      null => null,
    },
    opening: g.opening,
    puts: [for (final p in g.puts) GoalPut(day(p.on), p.amount)],
    closedOn: switch (g.closedOn) {
      final closed? => day(closed),
      null => null,
    },
  );

  Capture capture(Capture c) {
    final on = dayOf(c.at);
    final moved = day(on);
    return Capture(
      id: c.id,
      amount: c.amount,
      at: moved.add(c.at.difference(on)),
      merchant: c.merchant,
      sources: c.sources,
      lastFour: c.lastFour,
      kind: c.kind,
      invoice: c.invoice,
      // The message as the bank writes it says its day.
      text: c.text?.replaceAll(_written(on), _written(moved)),
      state: c.state,
    );
  }

  static String _written(DateTime day) =>
      BusinessDate.of(day).toString().replaceAll('-', '/');
}
