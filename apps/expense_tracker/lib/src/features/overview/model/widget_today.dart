import 'dart:math';

import 'package:core/foundation_values.dart' show Currency;
import 'package:design/display/amount.dart';
import 'package:design/words/status_words.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import '../../../core/messages/amount_messages.dart' show usedShare;
import '../../../core/messages/widget_messages.dart';

/// 今天還能花 on the home screen, for one day of [month]: its words, its
/// figure, a line under it, how much of its share is used and how it
/// stands. [spent] is what the day has spent and [before] what the month
/// had before it, held against [allowance], the whole budget's; null when
/// none is set.
///
/// [state] is the month's own (`budgetLook`): once the month is over its
/// budget the widget says by how much, not that nothing is left today. A
/// day over its own share is near, not over: tomorrow's is worked out
/// afresh. Without [amounts] no amount is in it, only the share used.
Map<String, Object?> todayFace({
  required bool amounts,
  required int month,
  required int? allowance,
  required int before,
  required int spent,
  required int daysLeft,
  required String state,
}) {
  final spentLine = !amounts
      ? ''
      : spent > 0
      ? WidgetWords.spentSoFar(amountIn(spent, Currency.ntd))
      : WidgetWords.nothingToday;
  if (allowance == null) {
    return _face(
      amounts ? WidgetWords.spentToday : WidgetWords.budgetToday,
      amounts ? amountIn(max(0, spent), Currency.ntd) : '—',
      WidgetWords.noBudget,
    );
  }
  final over = before + spent - allowance;
  if (over > 0) {
    return _face(
      amounts ? WidgetWords.monthOver(month) : WidgetWords.monthBudget(month),
      amounts
          ? amountIn(over, Currency.ntd)
          : usedShare(percent(before + spent, allowance)),
      amounts ? spentLine : StatusWords.over,
      progress: 100,
      state: state,
    );
  }
  final day = dayShare(
    allowance: allowance,
    before: before,
    spent: spent,
    daysLeft: daysLeft,
  );
  final used = day.share == 0 ? 100 : percent(max(0, spent), day.share);
  return _face(
    !amounts
        ? WidgetWords.budgetToday
        : day.left < 0
        ? WidgetWords.overToday
        : WidgetWords.leftToday,
    amounts ? amountIn(day.left.abs(), Currency.ntd) : usedShare(used),
    spentLine,
    progress: used.clamp(0, 100),
    // 「快到了」 of the statuses' ids (status.dart), for its colour alone.
    state: day.left < 0 ? 'near' : '',
  );
}

Map<String, Object?> _face(
  String label,
  String figure,
  String detail, {
  int? progress,
  String state = '',
}) => {
  'dayLabel': label,
  'dayFigure': figure,
  'dayDetail': detail,
  'dayProgress': progress,
  'dayState': state,
};
