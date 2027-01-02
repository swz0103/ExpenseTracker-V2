import 'package:expense_tracker/src/core/ledger/ledger.dart';

import '../state_fingerprint.dart';

/// Every record of [l] in its order, and every figure a screen reads of
/// it. [trashTimes] false leaves out when each record was deleted, which
/// a book read back after a refused write tells anew.
Map<String, String> wholeState(Ledger l, {bool trashTimes = true}) => {
  for (final MapEntry(:key, :value) in state(l, order: true).entries)
    key: trashTimes
        ? value
        : value.replaceAll(RegExp(r'"(clock|at)":\d+'), '"clock":0'),
  ..._accountFigures(l),
  ..._recurringFigures(l),
  'found by a word': _ids(l.searchService.search('全')),
  'found by an amount': _ids(l.searchService.search('12')),
  'tags': '${l.nameService.tagStats} ${l.nameService.tagsByYear}',
  'latest tag': '${l.nameService.latestTag}',
  'merchants': '${l.nameService.merchantStats}',
  'accounts last used': '${l.entryQueryService.lastUsedOn}',
  'problems': '${l.integrityService.problems()}',
  'to review':
      '${[for (final r in l.recordsNeedingReview()) '${r.record} ${r.shape}']}',
};

String _ids(Iterable<Entry> entries) => '${[for (final e in entries) e.id]}';

Map<String, String> _accountFigures(Ledger l) {
  final s = l.statementService, b = l.balanceService;
  return {
    for (final a in l.accounts.all) ...{
      'entries of ${a.id}': _ids(b.entriesOf(a.id)),
      'balances of ${a.id}':
          '${b.finalBalance(a.id)} ${b.flowOf(a.id, l.today)} '
          '${b.firstChange(a.id)}',
      if (a.kind == AccountKind.card && a.closingDay != null)
        'bill of ${a.id}':
            '${s.statement(a)} ${s.billStatus(a)} ${s.statementDue(a)} '
            '${s.spentSince(a)} ${s.notBilled(a)} ${s.nextClose(a)} '
            '${s.overpaid(a)} ${_ids(s.unbilled(a))} ${[for (final e in s.instalmentsOn(a)) '${e.id} ${b.stillToBill(e)}']}',
      if (a.kind == AccountKind.loan)
        'loan ${a.id}':
            '${b.loanPaid(a.id)} ${b.loanPaidWhole(a.id)} ${b.loanStart(a)}',
    },
  };
}

Map<String, String> _recurringFigures(Ledger l) {
  final from = l.today.subtract(const Duration(days: 200));
  return {
    for (final r in l.recurring.all)
      'bookings of ${r.id}':
          '${l.recurringService.settled(r)} '
          '${l.recurringService.unpostedDates(r, from: from, to: l.today)} '
          '${_ids(l.recurringService.bookingsOf(r))}',
  };
}

/// Where the balances of [l] to today, or the sums of its last eight
/// months, are not what its entries alone add up to: worked out here with
/// none of the app's sums.
List<String> wrongSums(Ledger l) => [
  for (final a in l.accounts.all)
    if (a.kind != AccountKind.card)
      if ((_balanceOf(l, a), l.balanceService.balance(a.id))
          case (final own, final shown) when own != shown)
        'balance of ${a.id}: $own, shown $shown',
  for (var back = 0; back < 8; back++)
    ..._wrongIn(l, DateTime.utc(l.today.year, l.today.month - back)),
];

int _balanceOf(Ledger l, Account a) {
  var sum = a.opening;
  for (final e in l.entries.all) {
    if (e.date.isAfter(l.today)) continue;
    if (e.type == EntryType.transfer && e.to == a.id) {
      sum += e.received ?? e.amount;
    }
    if (e.account != a.id) continue;
    sum += switch (e.type) {
      EntryType.expense => -e.amount,
      EntryType.income => e.amount,
      EntryType.transfer || EntryType.buy => -e.amount - e.fee,
      EntryType.sell => e.amount - e.fee - e.tax,
      EntryType.dividend => e.amount - e.tax - e.fee,
    };
  }
  return sum;
}

List<String> _wrongIn(Ledger l, DateTime month) {
  final plainFees = standingName(l.categories.all, feeCategory);
  var income = 0, spent = 0;
  final under = <String, int>{};
  void spend(String category, int amount) {
    spent += amount;
    under[category] = (under[category] ?? 0) + amount;
  }

  for (final e in l.entries.all) {
    if (e.date.isAfter(l.today)) continue;
    if (e.date.year != month.year || e.date.month != month.month) continue;
    final worth = e.home ?? e.amount;
    switch (e.type) {
      case EntryType.expense || EntryType.income
          when e.type == EntryType.expense || e.isRefund:
        final sign = e.isRefund ? -1 : 1;
        if (e.parts.isEmpty || e.home != null) {
          spend(e.category, sign * worth);
        } else {
          for (final (category, amount) in e.parts) {
            spend(category, sign * amount);
          }
        }
      case EntryType.income:
        income += worth;
      case EntryType.dividend:
        income += e.amount - e.tax;
      case EntryType.transfer when e.fee > 0:
        spend(e.feeAs ?? plainFees, e.fee);
      case _:
    }
  }
  final report = l.reportService;
  final shownUnder = report.spendingBetween(
    month,
    DateTime.utc(month.year, month.month + 1, 0),
  );
  final shown = (
    report.income(month.year, month.month),
    report.expense(month.year, month.month),
  );
  return [
    if (shown != (income, spent))
      'income and spending of $month: ${(income, spent)}, shown $shown',
    for (final c in {...under.keys, ...shownUnder.keys})
      if ((under[c] ?? 0) != (shownUnder[c] ?? 0))
        '$c in $month: ${under[c]}, shown ${shownUnder[c]}',
  ];
}

/// What the records of [l] name that it does not have: an account, a
/// category, the purchase of a refund; and an entry kept twice.
List<String> namedAndGone(Ledger l) {
  final categories = {for (final c in l.categories.all) c.name};
  final entries = [for (final e in l.entries.all) e];
  final trashed = [for (final t in l.trash.all) t.entry];
  final ids = {for (final e in entries) e.id};
  Iterable<String> ofEntry(Entry e) => {
    for (final id in [e.account, ?e.to])
      if (!l.accounts.contains(id)) 'account $id of ${e.id}',
    for (final name in [
      if (e.type == EntryType.expense ||
          e.type == EntryType.income ||
          e.type == EntryType.dividend) ...[
        e.category,
        for (final (name, _) in e.parts) name,
      ],
      ?e.feeAs,
    ])
      if (!categories.contains(name)) 'category $name of ${e.id}',
  };
  return [
    ...entries.expand(ofEntry),
    ...trashed.expand(ofEntry),
    for (final e in entries)
      if (e.refundOf case final original? when !ids.contains(original))
        'purchase $original of ${e.id}',
    for (final b in l.budgets.all)
      if (b.tag == null &&
          b.category != allSpending &&
          b.category != allInvesting &&
          !categories.contains(b.category))
        'category ${b.category} of a budget',
    for (final r in l.recurring.all) ...[
      if (!categories.contains(r.category)) 'category ${r.category} of ${r.id}',
      if (!l.accounts.contains(r.account)) 'account ${r.account} of ${r.id}',
    ],
    for (final c in l.categories.all)
      if (c.parent case final parent? when !categories.contains(parent))
        'category $parent over ${c.name}',
    if (ids.length != entries.length) 'an entry twice',
    for (final e in trashed)
      if (ids.contains(e.id)) '${e.id} in the book and deleted',
  ];
}
