import 'dart:math' show max;

import 'package:core/time/utc_days.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show entryIsUnder, spendingUnder;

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
      return PastPace(days: days, perDay: spent ~/ days, saved: total - spent);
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

  /// Whether [entry]'s spending counts against [budget] ([spentAgainst]):
  /// any for the total, one carrying its tag for a tag budget, and one
  /// with a part under its category, subcategories included (D54).
  bool touches(Budget budget, Entry entry) {
    if (entry.type != EntryType.expense) return false;
    if (budget.category == allSpending) return true;
    if (budget.tag case final tag?) return entry.tags.contains(tag);
    return entryIsUnder(entry, budget.category, _book.parentOf);
  }

  /// Whether [entry], just saved, left a budget it counts against
  /// ([touches]) over its allowance for its month.
  bool overAfter(Entry entry) {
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
  /// with [Budget.carry], plus what was left of the month before's limit,
  /// when it counted then. Only the month before: a leftover does not
  /// pile up. What is left is at most that limit: a month whose refunds
  /// of older purchases came to more than it spent (D65) leaves its whole
  /// limit, not more (review 48 #5).
  int allowance(Budget budget, int year, int month) {
    if (!budget.countsIn(year, month)) return 0;
    final limit = budget.limitIn(year, month);
    if (!budget.carry || limit == 0) return limit;
    final last = monthStart(DateTime.utc(year, month), -1);
    if (!budget.countsIn(last.year, last.month)) return limit;
    final before = budget.limitIn(last.year, last.month);
    final left = before - spentAgainst(budget, last.year, last.month);
    return limit + left.clamp(0, before);
  }
}

/// What 預算's two cards show of a month's spending against the whole
/// budget ([BudgetService.pace]).
sealed class BudgetPace {
  const BudgetPace();
}

/// A month gone by: what was spent a day over its [days], and what was
/// [saved] against the budget (below nothing: over it).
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
