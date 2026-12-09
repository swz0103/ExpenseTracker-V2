import 'package:core/foundation_values.dart' show YearMonth;

import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_entries/model/budget_reads.dart';

import 'budget_service.dart';
import 'budget_status.dart';

/// What a budget covers: all spending, a tag's, or a category's.
enum BudgetScope {
  all,
  tag,
  category;

  /// The scope of the budget named [name]: [allSpending], `#` and a tag,
  /// or a category.
  static BudgetScope of(String name) => name == allSpending
      ? all
      : name.startsWith('#')
      ? tag
      : category;
}

/// One budget in a month: what counts against it and what it allows.
final class BudgetLine {
  const BudgetLine(this.budget, this.spent, this.allowance);

  final Budget budget;
  final int spent;

  /// The limit for the month, with what was carried in.
  final int allowance;

  /// The share used; 0 for a budget that allows nothing.
  double get share => allowance == 0 ? 0 : spent / allowance;

  /// Within, near its warning share, or over.
  BudgetStatus get status => budgetStatus(
    spent: spent,
    limit: allowance,
    warningPercent: budget.warning,
  );
}

/// What 預算管理 shows for one month: all spending against the whole
/// budget, and each category's and tag's budget, the most used first.
final class BudgetMonth {
  BudgetMonth.of(this.month, {required this._book, required this._service});

  final BudgetSpending _book;
  final BudgetService _service;
  final YearMonth month;

  int get _year => month.year;
  int get _month => month.month;

  /// All spending of the month.
  late final int spent = _book.expense(_year, _month);

  /// The budget for all spending; a limit of 0 when none is set.
  Budget get whole => _book.budgetFor(allSpending);

  /// What the whole budget allows this month.
  late final int total = _service.allowance(whole, _year, _month);

  /// Where all spending stands against [total]: within, near the whole
  /// budget's warning share, or over; null when it allows nothing
  /// ([BudgetService.wholeStatus]).
  late final BudgetStatus? status = _service.wholeStatus(_year, _month);

  /// What counts against [budget] this month.
  int spentOn(Budget budget) =>
      BudgetScope.of(budget.category) == BudgetScope.all
      ? spent
      : _service.spentAgainst(budget, _year, _month);

  /// Each category's and tag's budget that allows something this month:
  /// the limit it had then (review 81 #3), from the month it counts on
  /// ([Budget.countsIn]); overspent first, then by the share used.
  late final List<BudgetLine> lines = [
    for (final b in _book.budgets)
      if (b.category != allSpending)
        if (_service.allowance(b, _year, _month) case final allowed
            when allowed > 0)
          BudgetLine(b, _service.spentAgainst(b, _year, _month), allowed),
  ]..sort((a, b) => b.share.compareTo(a.share));
}

/// The months 預算管理 can show: from the book's first to this one.
final class BudgetMonths {
  BudgetMonths(this._book);

  /// The book, whose day moves on: a page kept open past midnight moves
  /// on with it.
  final BudgetSpending _book;

  /// This month.
  YearMonth get now => YearMonth.of(_book.today);

  /// The month of the book's first entry.
  YearMonth get first => YearMonth.of(_book.firstDay);

  /// Whether a month before [month] can be shown.
  bool canGoBack(YearMonth month) => month.compareTo(first) > 0;

  /// Whether [month] is from the first month to this one.
  bool covers(YearMonth month) =>
      month.compareTo(first) >= 0 && month.compareTo(now) <= 0;

  /// [by] months on from [month]; null past this month or before the
  /// first.
  YearMonth? step(YearMonth month, int by) {
    final next = month.addMonths(by);
    return covers(next) ? next : null;
  }
}
