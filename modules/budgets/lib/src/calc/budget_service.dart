import 'dart:math' show max;

import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show spendingUnder;

import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_entries/model/budget_reads.dart';

import 'budget_status.dart';

/// The one [BudgetService] of a book, as every reader takes it (review
/// 115, R115-3): the app's ledger keeps its book apart from this module
/// (core needs no module, R86-4), so the ledger cannot hand the service
/// out itself; `ledger.budgetSpending.budgetService` is the one way the
/// app spells it, and no library of the app makes one of its own.
extension KeptBudgetService on BudgetSpending {
  /// [BudgetService.of] this book: made once, kept as long as it is.
  BudgetService get budgetService => BudgetService.of(this);
}

/// What has been spent against a budget, and where a month is heading,
/// read from [_book].
final class BudgetService {
  BudgetService(this._book);

  /// The one service over [book], made the first time it is asked for and
  /// kept as long as [book] is: the app's ledger keeps one book for its
  /// life (`Ledger.budgetSpending`), so 預算管理, 總覽, the reminders and
  /// the home widget all read the figures it remembers (review 86, R86-4:
  /// the ledger itself no longer knows the module).
  static BudgetService of(BudgetSpending book) =>
      _kept[book] ??= BudgetService(book);

  static final _kept = Expando<BudgetService>('budgets');

  final BudgetSpending _book;

  DateTime _today() => _book.today;

  /// What was spent against each budget's key in a month, kept while the
  /// book and its day stay as they were (review 81 #7: 預算管理 reads each
  /// one twice a build, this month's and, for a carry, last month's).
  final _spent = <(String, int, int), int>{};
  (int, DateTime)? _keptFor;

  /// The days of [year]/[month] gone by, today included, and all its
  /// days; every day of a month other than this one.
  (int, int) daysGone(int year, int month) {
    final days = monthEnd(year, month).day;
    final current = year == _today().year && month == _today().month;
    return (current ? _today().day : days, days);
  }

  /// What spending carrying [tag] came to in [year]/[month].
  int spentOnTag(String tag, int year, int month) {
    var total = 0;
    for (final e in countedOn(_book.inMonth(year, month), _today())) {
      if (e.tags.contains(tag)) total += e.spending;
    }
    return total;
  }

  /// The day of a month from which its month-end [forecast] is shown:
  /// before it, a week's pace says too little.
  static const forecastFrom = 7;

  /// Where [spent], all spending of [year]/[month], is heading by the
  /// month's end at the pace so far (D64): only the month's own spending
  /// is scaled by its days; a refund of a purchase of an earlier month
  /// counts in what was spent but is not scaled, and the forecast is
  /// never below nothing: on the month's last day, and for a month gone
  /// by, its spending, or nothing when its refunds outweigh it (TST-03:
  /// the last day read a negative forecast where the day before read 0).
  int forecast(int spent, int year, int month) {
    final (passed, days) = daysGone(year, month);
    if (passed >= days || passed == 0) return max(0, spent);
    final earlier = _earlierRefunds(year, month);
    final own = spent - earlier;
    final heading = own * days ~/ passed + _roundsUp(own * days, passed);
    return max(0, heading + earlier);
  }

  /// 1 when [numerator] / [denominator] rounds up, half away from zero.
  static int _roundsUp(int numerator, int denominator) {
    final rest = numerator.remainder(denominator).abs();
    if (rest * 2 < denominator) return 0;
    return numerator < 0 ? -1 : 1;
  }

  /// What the refunds of [year]/[month] that give back a purchase of an
  /// earlier month (or one no longer kept) take off its spending: a
  /// negative amount, or 0.
  int _earlierRefunds(int year, int month) {
    final first = DateTime.utc(year, month);
    var total = 0;
    for (final e in countedOn(_book.inMonth(year, month), _today())) {
      final of = e.refundOf;
      if (of == null) continue;
      final original = _book.byId(of);
      if (original == null || original.date.isBefore(first)) {
        total += e.spending;
      }
    }
    return total;
  }

  /// What 預算's two cards show of [spent], all spending of
  /// [year]/[month], against [total], the whole budget's allowance: for
  /// this month, what can still be spent a day and where the month is
  /// heading ([forecast], from [forecastFrom] days gone); for a month
  /// gone by, what was spent a day and what was saved.
  BudgetPace pace(int spent, int total, int year, int month) {
    final (passed, days) = daysGone(year, month);
    final current = year == _today().year && month == _today().month;
    if (!current) {
      // Rounded as the forecast is; refunds above spending spent nothing
      // a day, not less than nothing.
      return PastPace(
        days: days,
        perDay: spent > 0 ? divideRounded(spent, days) : 0,
        saved: total - spent,
      );
    }
    final left = total - spent;
    final remaining = days - passed + 1;
    return CurrentPace(
      daysLeft: remaining,
      perDay: left > 0 ? left ~/ remaining : 0,
      forecast: passed >= forecastFrom ? forecast(spent, year, month) : null,
      total: total,
    );
  }

  /// What counts against [budget] in [year]/[month]: all spending, the
  /// spending carrying its tag, or the share of spending under its
  /// category, its subcategories included (`spendingUnder`, D54); a 預定
  /// entry only once its day comes ([countsOn], D25).
  int spentAgainst(Budget budget, int year, int month) {
    final at = (_book.revision, _today());
    if (at != _keptFor) {
      _spent.clear();
      _keptFor = at;
    }
    return _spent[(budget.category, year, month)] ??= _spentAgainst(
      budget,
      year,
      month,
    );
  }

  int _spentAgainst(Budget budget, int year, int month) {
    if (budget.category == allSpending) return _book.expense(year, month);
    if (budget.tag case final tag?) return spentOnTag(tag, year, month);
    var total = 0;
    for (final e in countedOn(_book.inMonth(year, month), _today())) {
      total += spendingUnder(e, budget.category, _book.parentOf);
    }
    return total;
  }

  /// Whether [entry]'s spending counts against [budget]: what
  /// [spentAgainst] adds of it is not nothing (review 158, R158-5). The
  /// same rule: any spending for the total, a transfer's fee included;
  /// spending carrying its tag for a tag budget; a part of its spending
  /// ([Entry.spendingParts]) under its category, subcategories included
  /// (D54), a fee under the fee's category. A reconciliation, an income
  /// or a trade spends nothing and touches none.
  bool touches(Budget budget, Entry entry) {
    if (entry.spending == 0) return false;
    if (budget.category == allSpending) return true;
    if (budget.tag case final tag?) return entry.tags.contains(tag);
    return spendingUnder(entry, budget.category, _book.parentOf) != 0;
  }

  /// Whether [entry], just saved, left a budget it counts against
  /// ([touches]) over its allowance for its month. A refund gives back
  /// what was spent and puts none over, whatever it leaves.
  bool overAfter(Entry entry) {
    if (entry.spending <= 0) return false;
    final (year, month) = (entry.date.year, entry.date.month);
    for (final budget in _book.budgets) {
      if (!touches(budget, entry)) continue;
      final allowed = allowance(budget, year, month);
      if (allowed > 0 && spentAgainst(budget, year, month) > allowed) {
        return true;
      }
    }
    return false;
  }

  /// Each budget that allows something in [year]/[month] ([allowance]),
  /// the whole budget too, in the order set, with what was spent against
  /// it: the one answer to "does this budget allow anything" (review 158,
  /// R158-7) that 預算管理, the reminders and their list all read.
  List<BudgetLine> lines(int year, int month) => [
    for (final b in _book.budgets)
      if (allowance(b, year, month) case final allowed when allowed > 0)
        BudgetLine(b, spentAgainst(b, year, month), allowed),
  ];

  /// All spending of [year]/[month], what the whole budget allows it and
  /// its warning share; null when it allows nothing (none set): what
  /// `wholeStatus` decides on (review 48 #6).
  ({int spent, int allowed, int warning})? wholeBudget(int year, int month) {
    final whole = _book.budgetFor(allSpending);
    final allowed = allowance(whole, year, month);
    if (allowed <= 0) return null;
    return (
      spent: _book.expense(year, month),
      allowed: allowed,
      warning: whole.warning,
    );
  }

  /// The whole budget's status: the one reading 更多, the overview, the
  /// home widget and 預算管理 all show (review 48 #6). Where all spending
  /// of [year]/[month] stands against what the whole budget allows it:
  /// within, near its warning share, or over; null when it allows nothing
  /// (none set).
  BudgetStatus? wholeStatus(int year, int month) {
    final whole = wholeBudget(year, month);
    if (whole == null) return null;
    return budgetStatus(
      spent: whole.spent,
      limit: whole.allowed,
      warningPercent: whole.warning,
    );
  }

  /// [budget]'s limit for [year]/[month], the one it had then (D128);
  /// nothing in a month before it counted ([Budget.countsIn]):
  /// in one that carries ([Budget.carriesIn]), plus what was left of the month before's limit,
  /// when it counted then. Only the month before: a leftover does not
  /// pile up. What is left is at most that limit: a month whose refunds
  /// of older purchases came to more than it spent (D65) leaves its whole
  /// limit, not more (review 48 #5).
  int allowance(Budget budget, int year, int month) {
    if (!budget.countsIn(year, month)) return 0;
    return allowanceAsSet(
      budget,
      year,
      month,
      limit: budget.limitIn(year, month),
      carry: budget.carriesIn(year, month),
    );
  }

  /// What [budget] would allow in [year]/[month] with [limit] that month
  /// and [carry] on or off: [allowance] as it reads once they are saved.
  /// The budget form's bar reads it while they are changed, so it is held
  /// against what 預算管理 will show, a carry in included (review 158,
  /// R158-7).
  int allowanceAsSet(
    Budget budget,
    int year,
    int month, {
    required int limit,
    required bool carry,
  }) {
    if (!carry || limit == 0) return limit;
    final last = monthStart(DateTime.utc(year, month), -1);
    if (!budget.countsIn(last.year, last.month)) return limit;
    final before = budget.limitIn(last.year, last.month);
    final left = before - spentAgainst(budget, last.year, last.month);
    return limit + left.clamp(0, before);
  }

  /// What a carry adds to [budget]'s limit of [year]/[month]: what the
  /// month before left of its own ([allowance]); 0 without a carry or in a
  /// month it does not count. What 預算管理 writes as 含結轉, and, read for
  /// the month after, what a month gone by carries on.
  int carriedIn(Budget budget, int year, int month) =>
      budget.countsIn(year, month)
      ? allowance(budget, year, month) - budget.limitIn(year, month)
      : 0;
}

/// One budget in a month: what counts against it and what it allows
/// ([BudgetService.lines]).
final class BudgetLine {
  const BudgetLine(this.budget, this.spent, this.allowance);

  final Budget budget;
  final int spent;

  /// The limit for the month, with what was carried in.
  final int allowance;

  /// The share used; 0 for a budget that allows nothing. Over 1 when
  /// overspent: what the lines are ordered by.
  double get share => allowance == 0 ? 0 : spent / allowance;

  /// The share a bar or a ring fills ([barShare]).
  double get filled => barShare(spent, allowance);

  /// Within, near its warning share, or over.
  BudgetStatus get status => budgetStatus(
    spent: spent,
    limit: allowance,
    warningPercent: budget.warning,
  );
}

/// What one day may take of a month's budget, and what it has taken
/// ([dayShare]).
final class DayShare {
  const DayShare({required this.share, required this.spent});

  /// What was not spent before the day, shared evenly over the days left,
  /// the day included; never below nothing.
  final int share;

  /// What the day has spent; below nothing when refunds outweigh it.
  final int spent;

  /// What the day may still take; below nothing, it took more than its
  /// share.
  int get left => share - spent;
}

/// The share of a month's [allowance] a day with [daysLeft] days left,
/// itself included, may take, [before] having been spent before it and
/// [spent] on it: 今天還能花 of the home-screen widget. Spending today
/// comes off today's share alone, where 每天可以花 on 預算
/// ([CurrentPace.perDay]) spreads it over the days left: the two are the
/// same until something is spent.
DayShare dayShare({
  required int allowance,
  required int before,
  required int spent,
  required int daysLeft,
}) => DayShare(share: max(0, allowance - before) ~/ daysLeft, spent: spent);

/// How much of a bar or ring [spent] fills against [allowance]: from 0
/// (nothing allowed, or refunds above spending) to 1 (all of it or over).
/// The one reading of 預算管理's squares and the budget form's bar
/// (review 158, R158-7).
double barShare(int spent, int allowance) =>
    allowance <= 0 ? 0.0 : (spent / allowance).clamp(0.0, 1.0);

/// What 預算's two cards show of a month's spending against the whole
/// budget ([BudgetService.pace]).
sealed class BudgetPace {
  const BudgetPace();
}

/// A month gone by: what was spent a day over its [days], rounded and
/// never below nothing, and what was [saved] against the budget (below
/// nothing: over it).
final class PastPace extends BudgetPace {
  const PastPace({
    required this.days,
    required this.perDay,
    required this.saved,
  });

  final int days;
  final int perDay;
  final int saved;
}

/// This month: what can still be spent a day over the [daysLeft] days
/// left, today included, and where the month is heading ([forecast]),
/// null before [BudgetService.forecastFrom] days have gone.
final class CurrentPace extends BudgetPace {
  const CurrentPace({
    required this.daysLeft,
    required this.perDay,
    required this.forecast,
    required this.total,
  });

  final int daysLeft;
  final int perDay;
  final int? forecast;

  /// The whole budget's allowance the forecast is held against.
  final int total;

  /// Whether the month is heading past [total].
  bool get overBudget => (forecast ?? 0) > total;
}
