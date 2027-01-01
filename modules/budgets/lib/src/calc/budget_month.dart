import 'package:core/foundation_values.dart' show YearMonth;

import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_entries/model/budget_reads.dart';

import 'budget_service.dart';
import 'budget_status.dart';

/// What a budget covers: all spending, buying shares, a tag's spending,
/// or a category's.
enum BudgetScope {
  all,
  investing,
  tag,
  category;

  /// The scope of the budget named [name]: [allSpending], [allInvesting],
  /// `#` and a tag, or a category.
  static BudgetScope of(String name) => switch (name) {
    allSpending => all,
    allInvesting => investing,
    _ when name.startsWith('#') => tag,
    _ => category,
  };
}

/// What 預算管理 shows for one month: what the whole budget counts
/// against it, and every other budget, the most used first.
final class BudgetMonth {
  BudgetMonth.of(this.month, {required this._book, required this._service});

  final BudgetSpending _book;
  final BudgetService _service;
  final YearMonth month;

  int get _year => month.year;
  int get _month => month.month;

  /// What the whole budget counts of the month; with none, all its
  /// spending.
  late final int spent = total == 0
      ? _book.expense(_year, _month)
      : _service.wholeSpending(_year, _month);

  /// The budget for all spending; a limit of 0 when none is set.
  Budget get whole => _book.budgetFor(allSpending);

  /// What the whole budget allows this month.
  late final int total = _service.allowance(whole, _year, _month);

  /// Where [spent] stands against [total]: within, near the whole
  /// budget's warning share, or over; null when it allows nothing
  /// ([BudgetService.wholeStatus]).
  late final BudgetStatus? status = _service.wholeStatus(_year, _month);

  /// How much more than the whole budget the limits inside it come to
  /// ([BudgetService.overAllotted]); 0 when they fit.
  late final int overAllotted = _service.overAllotted(_year, _month);

  /// What counts against [budget] this month.
  int spentOn(Budget budget) =>
      BudgetScope.of(budget.category) == BudgetScope.all
      ? spent
      : _service.spentAgainst(budget, _year, _month);

  /// Each budget but the whole one that allows something this month:
  /// the limit it had then, from the month it counts on
  /// ([Budget.countsIn]); overspent first, then by the share used.
  late final List<BudgetLine> lines = [
    for (final line in _service.lines(_year, _month))
      if (line.budget.category != allSpending) line,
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
