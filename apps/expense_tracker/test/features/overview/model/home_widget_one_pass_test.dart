import 'dart:math';

import 'package:core/foundation_values.dart'
    show BusinessDate, YearMonth, startOfWeek, weekdayIndex;
import 'package:core/time/utc_days.dart';
import 'package:design/display/amount.dart';
import 'package:expense_tracker/design_system/display/status.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/messages/widget_messages.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/features/overview/model/home_widget.dart';
import 'package:expense_tracker/src/features/overview/ui/overview.dart'
    show widgetBookOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/calc/budget_status.dart';

// Review 115 R115-7: the snapshot reads each day of the month once. What
// it writes must be what it wrote when every day ahead read its own week:
// [_before] is the snapshot as it was before that change, kept here only
// to be compared with.

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  Entry spend(String id, DateTime date, int amount) => Entry(
    id: id,
    date: date,
    type: EntryType.expense,
    amount: amount,
    account: 'bank',
    category: '飲食',
  );

  // Spending on many days of two months and the month before's last
  // week, several entries on one day; those after the day written are
  // 預定 until their day.
  final entries = [
    for (final (i, (m, d, amount)) in const [
      (9, 27, 700),
      (9, 28, 300),
      (9, 30, 1200),
      (10, 1, 450),
      (10, 1, 50),
      (10, 3, 9000),
      (10, 7, 120),
      (10, 12, 3300),
      (10, 18, 80),
      (10, 20, 2500),
      (10, 22, 8000),
      (10, 25, 640),
      (10, 31, 999),
      (11, 1, 100),
      (11, 2, 4000),
      (11, 15, 250),
      (11, 29, 7000),
      (11, 30, 30),
    ].indexed)
      spend('e$i', DateTime.utc(2026, m, d), amount),
  ];

  Ledger on(DateTime today, List<Budget> budgets) => Ledger(
    today: today,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: entries,
    holdings: const [],
    budgets: budgets,
    recurring: const [],
    dataSource: _Nowhere(),
  );

  test('the snapshot read in one pass is the snapshot read day by day, '
      'every day of two months, each way of showing it', () {
    var compared = 0;
    for (final budgets in [
      const [Budget(allSpending, 20000)],
      const [Budget(allSpending, 15000)],
      const <Budget>[],
    ]) {
      for (final month in [10, 11]) {
        final last = monthEnd(2026, month).day;
        for (var d = 1; d <= last; d++) {
          final book = widgetBookOf(on(DateTime.utc(2026, month, d), budgets));
          for (final figures in WidgetFigures.values) {
            expect(
              widgetSnapshot(book, figures),
              _before(book, figures),
              reason: '2026-$month-$d, $figures, $budgets',
            );
            compared++;
          }
        }
      }
    }
    expect(compared, 3 * (31 + 30) * WidgetFigures.values.length);
  });
}

Map<String, Object?>? _before(WidgetBook book, WidgetFigures figures) {
  if (figures == WidgetFigures.off) return null;
  if (figures == WidgetFigures.amounts && book.amountsHidden) return null;
  final today = book.today;
  final m = today.month;
  final written = BusinessDate.of(today);
  final whole = _wholeBudget(book);
  final allowance = whole == null
      ? null
      : book.budgetService.allowance(whole, today.year, today.month);
  final hasBudget = allowance != null && allowance > 0;
  // What the whole budget's status is decided on (wholeStatus), held
  // against the month's spending as it stands on the day shown.
  final limits = hasBudget
      ? book.budgetService.wholeBudget(today.year, today.month)
      : null;
  final days = monthEnd(today.year, m).day;
  const noBudget = '沒有設定每月總預算';

  // What the widget shows on [day], the month having spent [spent] by
  // then: the one place each figure is worked out, for the day written
  // and every day ahead alike.
  Map<String, Object?> face(BusinessDate day, int spent) {
    // Decided by the budget rules, worded by the status presentation: the
    // widget shows these words and colours by `state`.
    final status = limits == null
        ? null
        : budgetStatus(
            spent: spent,
            limit: limits.allowed,
            warningPercent: limits.warning,
          );
    final over = status is BudgetOver;
    final state = status == null ? '' : budgetLook(status).id;
    final used = hasBudget ? percent(spent, allowance) : null;
    final pace = hasBudget ? percent(day.day, days) : null;
    // The same days as 總覽's week, from Sunday, each as it counts on
    // [day]: a 預定 entry once its day has come.
    final first = startOfWeek(day).asUtcMidnight;
    final daySpent = [
      for (var i = 0; i < 7; i++)
        book.reportService.spentOn(
          first.add(Duration(days: i)),
          asOf: day.asUtcMidnight,
        ),
    ];
    final weekday = weekdayIndex(day);
    final week = _weekHeights(daySpent, weekday);
    if (figures != WidgetFigures.amounts) {
      // No amount at all: the share used, and the week only as heights.
      return {
        'figure': used == null ? '—' : '已用 $used%',
        'detail': used == null
            ? noBudget
            : over
            ? StatusWords.over
            : '',
        'state': state,
        'progress': used?.clamp(0, 100),
        'pace': pace,
        'week': week,
        'weekTotal': '',
        'today': weekday,
        'shortLabel': '$m 月預算',
        'shortFigure': used == null ? '—' : '已用 $used%',
      };
    }
    return {
      'figure': groupDigits(spent),
      'detail': status == null
          ? noBudget
          : '${budgetLead(status)} ${groupDigits(budgetFigure(status))}',
      'state': state,
      'progress': used?.clamp(0, 100),
      'pace': pace,
      'week': week,
      'weekTotal': groupDigits(daySpent.fold(0, (a, b) => a + b)),
      'today': weekday,
      'shortLabel': status == null
          ? '$m 月支出'
          : over
          ? '$m 月${StatusWords.over}'
          : '$m 月預算剩',
      'shortFigure': status == null
          ? groupDigits(spent)
          : groupDigits(budgetFigure(status)),
    };
  }

  // Each later day of the month, by its date: the month has spent by then
  // what it has today, and each day since as it counts once come.
  var spent = book.reportService.expense(today.year, m);
  final shown = face(written, spent);
  final ahead = <String, Object?>{};
  final start = written.asUtcMidnight;
  for (var n = 1; written.day + n <= days; n++) {
    final at = start.add(Duration(days: n));
    spent += book.reportService.spentOn(at, asOf: at);
    ahead[BusinessDate.of(at).toString()] = face(BusinessDate.of(at), spent);
  }
  final amounts = figures == WidgetFigures.amounts;
  return {
    'v': 2,
    'month': YearMonth(today.year, m).toString(),
    'date': written.toString(),
    'title': amounts ? '$m 月支出' : '$m 月預算',
    'budget': amounts && hasBudget ? '預算 ${groupDigits(allowance)}' : '',
    ...shown,
    'ahead': ahead,
    'stale': widgetStaleFace,
  };
}

/// The budget for all spending, or null when no total budget is set.
Budget? _wholeBudget(WidgetBook book) {
  Budget? total;
  for (final b in book.budgets.all) {
    if (b.category == allSpending && b.limit > 0) total = b;
  }
  return total;
}

/// Each day of [daySpent] as a share of the week's largest day, -1 for
/// the days after [weekday].
List<int> _weekHeights(List<int> daySpent, int weekday) {
  final most = daySpent.fold(0, (a, b) => max(a, b));
  return [
    for (var i = 0; i < 7; i++)
      i > weekday
          ? -1
          : most <= 0
          ? 0
          : percent(max(daySpent[i], 0), most),
  ];
}
