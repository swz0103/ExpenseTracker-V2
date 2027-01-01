import 'dart:math' show max;

import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show lineOf, spendingUnder;

import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_entries/model/budget_reads.dart';

import 'budget_status.dart';

/// The one [BudgetService] of a book, as every reader takes it:
/// the app's ledger keeps its book apart from this module
/// (core needs no module), so the ledger cannot hand the service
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
  /// the home widget all read the figures it remembers (the ledger itself no
  /// longer knows the module).
  static BudgetService of(BudgetSpending book) =>
      _kept[book] ??= BudgetService(book);

  static final _kept = Expando<BudgetService>('budgets');

  final BudgetSpending _book;

  DateTime _today() => _book.today;

  /// What was spent against each budget's key in a month, kept while the
  /// book and its day stay as they were (預算管理 reads each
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

  /// What buying shares took in [year]/[month], fees included
  /// ([Entry.invested]).
  int investedIn(int year, int month) {
    var total = 0;
    for (final e in countedOn(_book.inMonth(year, month), _today())) {
      total += e.invested;
    }
    return total;
  }

  /// The day of a month from which its month-end [forecast] is shown:
  /// before it, a week's pace says too little.
  static const forecastFrom = 7;

  /// Where [spent], what the whole budget counts of [year]/[month]
  /// ([wholeSpending]), is heading by the
  /// month's end at the pace so far: only the month's own spending
  /// is scaled by its days; a refund of a purchase of an earlier month
  /// and the shares bought, when it counts them, are in what was spent but
  /// not scaled ([_asItStands]), and the forecast is
  /// never below nothing: on the month's last day, and for a month gone
  /// by, its spending, or nothing when its refunds outweigh it (the last day
  /// read a negative forecast where the day before read 0).
  int forecast(int spent, int year, int month) {
    final (passed, days) = daysGone(year, month);
    if (passed >= days || passed == 0) return max(0, spent);
    final standing = _asItStands(year, month);
    final own = spent - standing;
    final heading = own * days ~/ passed + _roundsUp(own * days, passed);
    return max(0, heading + standing);
  }

  /// 1 when [numerator] / [denominator] rounds up, half away from zero.
  static int _roundsUp(int numerator, int denominator) {
    final rest = numerator.remainder(denominator).abs();
    if (rest * 2 < denominator) return 0;
    return numerator < 0 ? -1 : 1;
  }

  /// What of the whole budget's [year]/[month] says nothing of its pace:
  /// the refunds of purchases of before ([_earlierRefunds]), and the shares
  /// bought, a purchase or two a month rather than some every day.
  int _asItStands(int year, int month) =>
      _earlierRefunds(year, month) + (_investing ? investedIn(year, month) : 0);

  /// What the refunds of [year]/[month] that give back a purchase of an
  /// earlier month (or one no longer kept) take off its spending: a
  /// negative amount, or 0.
  /// Only what the whole budget counts, as the spending they are taken
  /// off.
  int _earlierRefunds(int year, int month) {
    final first = DateTime.utc(year, month);
    var total = 0;
    for (final e in countedOn(_book.inMonth(year, month), _today())) {
      final of = e.refundOf;
      if (of == null) continue;
      final original = _book.byId(of);
      if (original == null || original.date.isBefore(first)) {
        total += e.spending - _leftOut(e, _book.outside);
      }
    }
    return total;
  }

  /// What 預算's two cards show of [spent], what the whole budget counts
  /// of [year]/[month], against [total], the whole budget's allowance: for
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

  /// Whether the whole budget counts the shares bought
  /// ([Budget.investing]).
  bool get _investing => _book.budgetFor(allSpending).investing;

  /// What the whole budget counts of [year]/[month]: all spending but
  /// that under a category left out of it ([BudgetSpending.outside]), and
  /// the shares bought when it counts them ([Budget.investing]); by
  /// [outside] and [investing] as its form has them before they are saved.
  int wholeSpending(
    int year,
    int month, {
    Set<String>? outside,
    bool? investing,
  }) {
    final bought = investing ?? _investing ? investedIn(year, month) : 0;
    final out = outside ?? _book.outside;
    final all = _book.expense(year, month) + bought;
    if (out.isEmpty) return all;
    var left = 0;
    for (final e in countedOn(_book.inMonth(year, month), _today())) {
      left += _leftOut(e, out);
    }
    return all - left;
  }

  /// What the whole budget counts of [day] beside its spending, as of that
  /// day: the shares bought when it counts them, less what it leaves out.
  /// What the home widget adds to the day's spending.
  int besideSpendingOn(DateTime day) {
    final out = _book.outside;
    final investing = _investing;
    if (out.isEmpty && !investing) return 0;
    var beside = 0;
    for (final e in countedOn(_book.inMonth(day.year, day.month), day)) {
      if (e.date != day) continue;
      beside -= _leftOut(e, out);
      if (investing) beside += e.invested;
    }
    return beside;
  }

  /// What of [e]'s spending is under a category of [outside].
  int _leftOut(Entry e, Set<String> outside) {
    if (outside.isEmpty) return 0;
    var left = 0;
    for (final (name, value) in e.spendingParts) {
      if (lineOf(name, _book.parentOf).any(outside.contains)) left += value;
    }
    return left;
  }

  /// What counts against [budget] in [year]/[month]: [wholeSpending],
  /// what was bought ([investedIn]), the spending carrying its tag, or the
  /// share of spending under its category, its subcategories included
  /// (`spendingUnder`); a 預定 entry only once its day comes ([countsOn]).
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
    if (budget.category == allSpending) return wholeSpending(year, month);
    if (budget.category == allInvesting) return investedIn(year, month);
    if (budget.tag case final tag?) return spentOnTag(tag, year, month);
    var total = 0;
    for (final e in countedOn(_book.inMonth(year, month), _today())) {
      total += spendingUnder(e, budget.category, _book.parentOf);
    }
    return total;
  }

  /// Whether [entry]'s spending counts against [budget]: what
  /// [spentAgainst] adds of it is not nothing. The
  /// same rule: any spending for the total but what it leaves out, a
  /// transfer's fee included, and a purchase of shares when it counts them;
  /// spending carrying its tag for a tag budget; a part of its spending
  /// ([Entry.spendingParts]) under its category, subcategories included,
  /// a fee under the fee's category; a purchase of shares for
  /// [allInvesting]. A reconciliation, an income or any other trade spends
  /// nothing and touches none.
  bool touches(Budget budget, Entry entry) {
    final bought = entry.invested != 0;
    if (budget.category == allInvesting) return bought;
    if (budget.category == allSpending && bought) return budget.investing;
    if (entry.spending == 0) return false;
    if (budget.category == allSpending) {
      return entry.spending != _leftOut(entry, _book.outside);
    }
    if (budget.tag case final tag?) return entry.tags.contains(tag);
    return spendingUnder(entry, budget.category, _book.parentOf) != 0;
  }

  /// Whether [entry], just saved, left a budget it counts against
  /// ([touches]) over its allowance for its month. A refund gives back
  /// what was spent and puts none over, whatever it leaves.
  bool overAfter(Entry entry) {
    if (entry.spending <= 0 && entry.invested == 0) return false;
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

  /// How much more than the whole budget the limits inside it come to in
  /// [year]/[month], as set, without what is carried in: 0 when they fit,
  /// or when no whole budget is set. Each part of the spending is counted
  /// once: a category under one with a limit of its own is inside that
  /// one's; a tag's spending is some category's too, so its limit is not
  /// added, nor is one the whole budget leaves out. By [limits], [outside]
  /// and [investing] as a form has them before they are saved.
  int overAllotted(
    int year,
    int month, {
    Map<String, int> limits = const {},
    Set<String>? outside,
    bool? investing,
  }) {
    final set = {
      for (final b in _book.budgets)
        if (b.countsIn(year, month)) b.category: b.limitIn(year, month),
      ...limits,
    }..removeWhere((_, limit) => limit == 0);
    final whole = set.remove(allSpending);
    if (whole == null) return 0;
    final out = outside ?? _book.outside;
    final bought = investing ?? _investing;
    var inside = 0;
    for (final MapEntry(key: name, value: limit) in set.entries) {
      final counted = switch (name) {
        allInvesting => bought,
        _ when name.startsWith('#') => false,
        _ => switch (lineOf(name, _book.parentOf)) {
          final line =>
            !line.any(out.contains) && !line.skip(1).any(set.containsKey),
        },
      };
      if (counted) inside += limit;
    }
    return max(0, inside - whole);
  }

  /// Each budget that allows something in [year]/[month] ([allowance]),
  /// the whole budget too, in the order set, with what was spent against
  /// it: the one answer to "does this budget allow anything"
  ///  that 預算管理, the reminders and their list all read.
  List<BudgetLine> lines(int year, int month) => [
    for (final b in _book.budgets)
      if (allowance(b, year, month) case final allowed when allowed > 0)
        BudgetLine(b, spentAgainst(b, year, month), allowed),
  ];

  /// What the whole budget counts of [year]/[month], what it allows and
  /// its warning share; null when it allows nothing (none set): what
  /// `wholeStatus` decides on.
  ({int spent, int allowed, int warning})? wholeBudget(int year, int month) {
    final whole = _book.budgetFor(allSpending);
    final allowed = allowance(whole, year, month);
    if (allowed <= 0) return null;
    return (
      spent: spentAgainst(whole, year, month),
      allowed: allowed,
      warning: whole.warning,
    );
  }

  /// The whole budget's status: the one reading 更多, the overview, the
  /// home widget and 預算管理 all show. Where the spending it counts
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

  /// [budget]'s limit for [year]/[month], the one it had then;
  /// nothing in a month before it counted ([Budget.countsIn]):
  /// in one that carries ([Budget.carriesIn]), plus what was left of the month before's limit,
  /// when it counted then. Only the month before: a leftover does not
  /// pile up. What is left is at most that limit: a month whose refunds
  /// of older purchases came to more than it spent leaves its whole
  /// limit, not more.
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
  /// and [carry] on or off, and, for the whole budget, [outside] left out
  /// of it and the shares bought counted when [investing]: [allowance] as
  /// it reads once they are saved.
  /// The budget form's bar reads it while they are changed, so it is held
  /// against what 預算管理 will show, a carry in included.
  int allowanceAsSet(
    Budget budget,
    int year,
    int month, {
    required int limit,
    required bool carry,
    Set<String>? outside,
    bool? investing,
  }) {
    if (!carry || limit == 0) return limit;
    final last = monthStart(DateTime.utc(year, month), -1);
    if (!budget.countsIn(last.year, last.month)) return limit;
    final before = budget.limitIn(last.year, last.month);
    final asSet = outside != null || investing != null;
    final spent = asSet && budget.category == allSpending
        ? wholeSpending(
            last.year,
            last.month,
            outside: outside,
            investing: investing,
          )
        : spentAgainst(budget, last.year, last.month);
    final left = before - spent;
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
/// The one reading of 預算管理's squares and the budget form's bar.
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
