import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../calc/recurring_schedule.dart';
import '../calc/recurring_totals.dart';
import '../model/words.dart';
import 'recurring_looks.dart';
import 'recurring_rows.dart';

/// 全部項目: every running item, 支出 then 收入, each side with how many
/// and what they come to in the month shown; a spending item also with
/// what it costs a year and its share of them all, the dearest first.
class RecurringItems extends StatelessWidget {
  const RecurringItems({
    super.key,
    required this.scope,
    required this.plan,
    required this.totals,
    required this.monthName,
  });

  final RecurringScope scope;

  /// What falls due in the month shown ([monthPlan]), and its name (本月,
  /// 11 月).
  final Map<int, List<Due>> plan;
  final RecurringTotals totals;
  final String monthName;

  @override
  Widget build(BuildContext context) {
    final years = totals.yearlyRows;
    final counted = {for (final (r, _) in years) r.id};
    final running = [
      for (final r in scope.book.items)
        if (r.active) r,
    ];
    if (running.isEmpty) {
      return const EmptyState(
        glyph: Glyph.cycleCalendar,
        color: ToolColors.recurring,
        message: RecurringWords.noRunning,
      );
    }
    final (income, spending) = (
      [
        for (final r in running)
          if (r.income) (r, null),
      ],
      [
        ...years,
        // Worth nothing over the year ahead, or not yet known: no rate, or
        // no day left.
        for (final r in running)
          if (!r.income && !counted.contains(r.id)) (r, null),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._side(context, Words.expense, spending, income: false),
        ..._side(context, Words.income, income, income: true),
      ],
    );
  }

  /// One side's heading over its rows; nothing when it has none.
  List<Widget> _side(
    BuildContext context,
    String title,
    List<(Recurring, int?)> rows, {
    required bool income,
  }) {
    if (rows.isEmpty) return const [];
    final month = totals.ofMonth(plan, income: income);
    String side(String sum) =>
        RecurringWords.sideCount(rows.length, monthName, sum);
    return [
      const SizedBox(height: Space.s6),
      TitleRow(
        title,
        trailing: KeepFigures(
          child: Text(
            side(scope.shown.money(month)),
            semanticsLabel: side(
              scope.shown.spoken(month, sense: AmountSense.plain),
            ),
            style: mutedSmall,
          ),
        ),
      ),
      for (final (i, (item, yearly)) in rows.indexed) ...[
        if (i > 0) const SizedBox(height: Space.s2),
        RecurringRow(
          scope: scope,
          item: item,
          yearly: yearly,
          total: totals.yearly,
          onTap: () => scope.edit(context, item: item),
        ),
      ],
    ];
  }
}

/// 已暫停: what pausing means, then each paused item in grey with 恢復.
class RecurringPaused extends StatelessWidget {
  const RecurringPaused({super.key, required this.scope, required this.paused});

  final RecurringScope scope;
  final List<Recurring> paused;

  @override
  Widget build(BuildContext context) {
    if (paused.isEmpty) {
      return const EmptyState(
        glyph: Glyph.cycleCalendar,
        color: ToolColors.recurring,
        message: RecurringWords.nonePaused,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(Space.s1, Space.s4, Space.s1, Space.s3),
          child: Text(RecurringWords.pausedHint, style: mutedSmall),
        ),
        for (final (i, r) in paused.indexed) ...[
          if (i > 0) const SizedBox(height: Space.s2),
          RecurringRow(
            scope: scope,
            item: r,
            grey: true,
            onTap: () => scope.edit(context, item: r),
            trailing: RecurringRestore(
              item: r,
              onPressed: () =>
                  scope.looks.refusalShown(context, () => scope.book.resume(r)),
            ),
          ),
        ],
      ],
    );
  }
}
