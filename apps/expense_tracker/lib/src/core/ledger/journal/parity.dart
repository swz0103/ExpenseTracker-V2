import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:kernel/kernel.dart';
import 'package:ledger_postings/calc/statement.dart';
import 'package:ledger_postings/model/vocabulary.dart';

import '../card_cycle.dart';

import 'package:ledger_entries/rules.dart' show byTopCategory, topOf;

import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/holding_repository.dart';
import '../services/balance_service.dart';
import '../services/report_service.dart';
import '../services/statement_service.dart';
import 'old_shapes.dart';

import 'package:core/time/utc_days.dart';

/// What the app shows today, as its own services work it out: the side
/// of the comparison the journal must match.
typedef TodaysFigures = ({
  /// Today, as the app counts it: an entry dated later is 預定 (D25),
  /// in none of the figures until its day.
  DateTime day,
  EntryReader entries,
  AccountReader accounts,
  HoldingReader holdings,
  BalanceService balances,
  ReportService reports,
  StatementService statements,

  /// The categories, whose tree the screens sum spending by (D54).
  CategoryReader categories,
});

/// A figure the app shows that the journal must give the same.
enum Figure {
  /// An account's balance at the end of a day.
  balance,

  /// A month's income, dividends included.
  income,

  /// A month's spending, less refunds, with transfer fees.
  spending,

  /// A month's spending under one category.
  categorySpending,

  /// A month's spending under one top category, its subcategories
  /// included (D54): what the report's blocks and 比較 show.
  categoryTree,

  /// A stock's shares, what they cost, its gain and its dividends.
  shares,
  cost,
  realised,
  dividends,

  /// What is still to pay on a card's last statement.
  statementDue,

  /// What the book is worth today, holdings at their price.
  netWorth,

  /// What the accounts a module claims for its balance-sheet row are
  /// worth today ([BookReader.balanceSheet]).
  sheetRow,

  /// How many accounts two modules both claim: none in a sound build.
  sheetClaims,

  /// What one currency's postings come to: zero in a sound book.
  trialBalance,

  /// A record the journal would not post at all.
  unposted,
}

/// One figure that differs: what, of which account, month, stock or
/// record (`subject`), when (`at`), and the two amounts.
typedef Difference = ({
  Figure figure,
  String subject,
  String at,
  int app,
  int postings,
});

/// What comparing a book's figures with its postings found.
sealed class Parity {
  const Parity({required this.figures, required this.shapes});

  /// How many figures were compared.
  final int figures;

  /// The old shapes the book has, by how many records.
  final Map<OldShape, int> shapes;
}

/// Every figure compared is the same.
final class InParity extends Parity {
  const InParity({required super.figures, required super.shapes});
}

/// Some figures differ.
final class OutOfParity extends Parity {
  const OutOfParity({
    required super.figures,
    required super.shapes,
    required this.differences,
  });

  final List<Difference> differences;
}

/// What of a book to compare: every account, month and stock, or those a
/// write touched (null: all of that kind).
typedef ParityScope = ({
  Set<String>? accounts,
  Set<int>? months,
  Set<String>? codes,
});

const ParityScope everything = (accounts: null, months: null, codes: null);

/// The app's own classification of the balance sheet's rows the modules
/// claim: which kinds of its accounts each row is for. Kept apart from
/// the modules' claims, which read the journal's accounts, so the parity
/// check compares the two (review 46, 1); a row a new module claims is
/// added here as it is installed, or the check says so.
const sheetRowKinds = <String, Set<AccountKind>>{
  // The loans module (modules/loans): loans taken out, and the people
  // paid for, signed (one the book owes lowers it).
  'loans.loans': {AccountKind.loan},
  'loans.people': {AccountKind.receivable},
};

/// Compares what [today] shows with what [reader] sums from the
/// postings, within [scope]: each account's balance at the end of each
/// day either side changes it, each month's income, spending and
/// spending by category, each stock's shares, cost, gain and dividends,
/// each card's statement due, each module's balance-sheet row, and that
/// every currency comes to zero.
/// [unposted] are records the journal refused; [shapes] the old shapes
/// met. [pause] runs between each figure's work, so a large book's check
/// does not hold the screen still. With [everyDay], balances are compared at the
/// end of every day from the day before the first change to the day
/// after the last, not only on the days they change.
Future<Parity> checkParity({
  required TodaysFigures today,
  required BookReader reader,
  ParityScope scope = everything,
  bool everyDay = false,
  Map<OldShape, int> shapes = const {},
  List<JournalRefusal> unposted = const [],
  Future<void> Function()? pause,
}) async {
  final differences = <Difference>[];
  var figures = 0;
  void check(Figure figure, String subject, String at, int app, int posted) {
    figures++;
    if (app != posted) {
      differences.add((
        figure: figure,
        subject: subject,
        at: at,
        app: app,
        postings: posted,
      ));
    }
  }

  bool inScope(Set<String>? within, String id) =>
      within == null || within.contains(id);

  // As of today (D25): a 預定 entry's postings are dated at its day. The
  // app counts it in a balance at that day or later, as the postings do,
  // but in no month's report or holding until the day comes: those are
  // read up to today.
  final now = Day.of(BusinessDate.of(today.day));

  // 1. Balances, at the end of each day either side changes them.
  final days = await _changeDays(today, pause);
  for (final a in today.accounts.all) {
    if (!inScope(scope.accounts, a.id)) continue;
    // Each figure's work its own slice (r13 F8): the account's sums read
    // here, its running balance worked out cold by the first day below.
    if (pause != null) await pause();
    final steps = reader.daySums(moneyAccount(a.id));
    final running = <int, int>{};
    var total = 0;
    for (final (day, amount) in steps) {
      total += amount;
      running[day.ymd] = total;
    }
    final changes = {...?days[a.id], for (final (day, _) in steps) day.ymd};
    final when = (everyDay ? _everyDay(changes) : changes.toList())..sort();
    var kept = 0;
    var k = 0;
    final sortedDays = running.keys.toList()..sort();
    for (final ymd in when) {
      if (pause != null) await pause();
      while (k < sortedDays.length && sortedDays[k] <= ymd) {
        kept = running[sortedDays[k++]]!;
      }
      final day = Day.stored(ymd);
      check(
        Figure.balance,
        a.id,
        '${day.date}',
        today.balances.balanceThrough(a.id, day.date.asUtcMidnight),
        kept,
      );
    }
    if (pause != null) await pause();
  }

  // 2. Each month's income, spending and spending by category.
  for (final month in _months(today.entries)) {
    if (pause != null) await pause();
    if (scope.months != null && !scope.months!.contains(month)) continue;
    final first = Day.ofMonthKey(month);
    final last = first.lastOfMonth;
    // Up to today: what a month after it holds is 預定 (an entry's
    // income and spending are posted at its own day); a month that has
    // not begun is read as nothing, never as a range ending before it
    // starts.
    final upTo = last.ymd > now.ymd ? now : last;
    final report = upTo.ymd < first.ymd ? null : reader.period(first, upTo);
    final label = '${first.year}-${first.month}';
    check(
      Figure.income,
      'book',
      label,
      today.reports.income(first.year, first.month),
      report?.incomeTotal ?? 0,
    );
    check(
      Figure.spending,
      'book',
      label,
      today.reports.expense(first.year, first.month),
      report?.spendingTotal ?? 0,
    );
    final app = today.reports.spendingBetween(
      first.date.asUtcMidnight,
      last.date.asUtcMidnight,
    )..removeWhere((_, v) => v == 0);
    final posted = <String, int>{};
    for (final MapEntry(key: id, value: amount)
        in report?.spending.entries ?? const <MapEntry<AccountId, int>>[]) {
      final name = reader.accounts[id]!.name;
      posted[name] = (posted[name] ?? 0) + amount;
    }
    posted.removeWhere((_, v) => v == 0);
    for (final name in {...app.keys, ...posted.keys}) {
      check(
        Figure.categorySpending,
        name,
        label,
        app[name] ?? 0,
        posted[name] ?? 0,
      );
    }
    // The same rolled up to each top category, as the screens show it:
    // the app's own roll-up against the postings summed under each top.
    String? parentOf(String name) => today.categories.byName(name).parent;
    final appTree = byTopCategory(
      today.reports.spendingBetween(
        first.date.asUtcMidnight,
        last.date.asUtcMidnight,
      ),
      parentOf,
    )..removeWhere((_, v) => v == 0);
    final postedTree = <String, int>{};
    for (final MapEntry(key: name, value: amount) in posted.entries) {
      final top = topOf(name, parentOf);
      postedTree[top] = (postedTree[top] ?? 0) + amount;
    }
    postedTree.removeWhere((_, v) => v == 0);
    for (final name in {...appTree.keys, ...postedTree.keys}) {
      check(
        Figure.categoryTree,
        name,
        label,
        appTree[name] ?? 0,
        postedTree[name] ?? 0,
      );
    }
  }

  // 3. Each stock: what the holdings list, and any the postings hold.
  int bySub(AccountId account, String code) => -reader
      .bySub(account, until: now)
      .where((l) => l.sub == code)
      .fold(0, (sum, l) => sum + l.amount);
  final listed = {for (final h in today.holdings.all) h.code: h};
  // What the trades leave of a stock not listed: compared all the same.
  final every = {for (final h in today.holdings.every) h.code: h};
  final held = {
    ...every.keys,
    for (final a in reader.accounts.where(tag: Tags.holding)) a.commodity!,
  };
  for (final code in held) {
    if (pause != null) await pause();
    if (!inScope(scope.codes, code)) continue;
    final account = holdingAccount(code);
    final shares = wholeUnits(reader.quantity(account, until: now));
    final h = listed[code];
    check(Figure.shares, code, 'now', h?.shares ?? 0, shares);
    // A stock the holdings do not list (sold out with nothing gained) is
    // compared as the trades left it.
    final kept = h ?? every[code];
    check(
      Figure.cost,
      code,
      'now',
      kept?.cost ?? 0,
      reader.balance(account, until: now),
    );
    check(
      Figure.realised,
      code,
      'now',
      kept?.realized ?? 0,
      bySub(Fixed.realisedGains, code),
    );
    check(
      Figure.dividends,
      code,
      'now',
      kept?.dividends ?? 0,
      bySub(Fixed.dividends, code),
    );
  }

  // 4. Each card's last statement.
  for (final a in today.accounts.all) {
    if (a.kind != AccountKind.card || !inScope(scope.accounts, a.id)) continue;
    if (pause != null) await pause();
    final (_, closed, _) = today.statements.statement(a);
    check(
      Figure.statementDue,
      a.id,
      '${BusinessDate.of(closed)}',
      today.statements.statementDue(a),
      statementDue(
        moneyAccount(a.id),
        Day.of(BusinessDate.of(closed)),
        reader,
        asOf: now,
      ),
    );
  }

  // 5. What the book is worth today, as the app counts it (the reader
  // values stocks and currencies as the app does: valuedAsTheApp).
  if (scope == everything) {
    if (pause != null) await pause();
    check(
      Figure.netWorth,
      'book',
      '$now',
      today.balances.netWorthAt(today.day),
      reader.netWorth(now).net,
    );
  }

  // 5b. Each module's balance-sheet row, against the app's own
  // classification of its accounts (sheetRowKinds), not the row's own
  // list: what the app counts for the accounts of the row's kinds, and
  // each of them in the row, so a claim that stops matching (a tag
  // renamed) is caught (review 46, 1); and no account claimed twice.
  if (scope == everything) {
    if (pause != null) await pause();
    final sheet = reader.balanceSheet(now);
    final inSheet = [
      for (final a in today.accounts.all)
        if (a.inNetWorth) a,
    ];
    for (final row in sheet.rows) {
      final kinds = sheetRowKinds[row.row] ?? const <AccountKind>{};
      final expected = [
        for (final a in inSheet)
          if (kinds.contains(a.kind)) a,
      ];
      check(
        Figure.sheetRow,
        row.row,
        '$now',
        expected.fold(
          0,
          (sum, a) => sum + today.balances.worthOf(a, until: today.day),
        ),
        row.worth,
      );
      final claimed = {...row.accounts, ...row.unvalued};
      final wanted = {for (final a in expected) moneyAccount(a.id)};
      check(
        Figure.sheetClaims,
        '${row.row} accounts',
        '$now',
        0,
        claimed.difference(wanted).length + wanted.difference(claimed).length,
      );
    }
    check(Figure.sheetClaims, 'book', '$now', 0, sheet.contested.length);
  }

  // 6. Every currency comes to zero.
  if (pause != null) await pause();
  for (final MapEntry(key: currency, value: sum)
      in reader.trialBalance().entries) {
    check(Figure.trialBalance, currency.value, 'all', 0, sum);
  }
  for (final refused in unposted) {
    check(Figure.unposted, refused.intent.value, _why(refused), 1, 0);
  }

  return differences.isEmpty
      ? InParity(figures: figures, shapes: shapes)
      : OutOfParity(figures: figures, shapes: shapes, differences: differences);
}

/// The days each account changes on today, by account: the day of each
/// entry paid from or into it, and each day an instalment is billed.
Future<Map<String, Set<int>>> _changeDays(
  TodaysFigures today,
  Future<void> Function()? pause,
) async {
  final days = <String, Set<int>>{};
  void add(String account, DateTime day) =>
      (days[account] ??= {}).add(Day.of(BusinessDate.of(day)).ymd);
  // Exception to as-of-today: a balance is compared on every day it
  // changes, a 預定 entry's day included (the app counts it from then).
  for (final e in today.entries.all) {
    if (pause != null) await pause();
    if (e.type == EntryType.expense && e.installments > 1) {
      for (final (day, _)
          in today.accounts.resolve(e.account).billingSteps(e)) {
        add(e.account, day);
      }
    } else {
      add(e.account, e.date);
    }
    if (e.to case final to?) add(to, e.date);
  }
  return days;
}

/// [changes] and every day from the day before the first of them to the
/// day after the last; the day before every record stays as it is.
List<int> _everyDay(Set<int> changes) {
  final dated = changes.where((d) => d != Day.beforeAll.ymd).toList()..sort();
  if (dated.isEmpty) return changes.toList();
  final last = Day.stored(dated.last).date.addDays(1);
  return [
    ...changes.where((d) => d == Day.beforeAll.ymd),
    for (
      var d = Day.stored(dated.first).date.addDays(-1);
      !d.isAfter(last);
      d = d.addDays(1)
    )
      Day.of(d).ymd,
  ];
}

/// Every month from the first entry's to the last's, as year × 100 +
/// month.
List<int> _months(EntryReader reader) {
  final entries = reader.all;
  if (entries.isEmpty) return const [];
  var first = entries.first.date;
  var last = first;
  for (final e in entries) {
    if (e.date.isBefore(first)) first = e.date;
    if (e.date.isAfter(last)) last = e.date;
  }
  return [
    for (final m in monthStarts(first, last))
      Day.of(BusinessDate.of(m)).monthKey,
  ];
}

/// Why the journal refused a record, in its own word.
String _why(JournalRefusal refused) => switch (refused) {
  Unbalanced() => 'unbalanced',
  UnknownAccount() => 'unknownAccount',
  CurrencyMismatch() => 'currencyMismatch',
  UnknownIntentType() => 'unknownIntentType',
  IntentNotFound() => 'intentNotFound',
  RuleRejected(:final code) => code,
  UnknownAmendment() => 'unknownAmendment',
  UnkeepableQuantity() => 'unkeepableQuantity',
};
