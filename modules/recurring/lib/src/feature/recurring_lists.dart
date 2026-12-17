import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../calc/recurring_totals.dart';
import '../calc/subscriptions.dart' show perMonth;

import 'package:ledger_entries/model/recurring.dart';

import '../model/words.dart';
import 'recurring_looks.dart';
import 'recurring_rows.dart';

// 管理固定項目, 訂閱與固定支出 and 已暫停.

/// A sub-page's frame: its header and what is under it.
class _SubPage extends StatelessWidget {
  const _SubPage({
    required this.title,
    required this.scope,
    required this.children,
    this.actions = const [],
  });

  final String title;
  final RecurringScope scope;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => HeadedList(
    padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
    header: CenterHeader(title, onBack: scope.nav.back, actions: actions),
    children: [...children],
  );
}

/// 管理固定項目: every active item as a square, 支出 then 收入, each
/// side with how many and what they come to a month.
class RecurringManage extends StatelessWidget {
  const RecurringManage({super.key, required this.scope});

  final RecurringScope scope;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The items, what they booked, their accounts and categories, and the
      // rates their yearly cost is valued at.
      listenable: scope.watch(market: true),
      builder: (context, _) {
        List<Widget> side(bool income) {
          final items = [
            for (final r in scope.book.items)
              if (r.active && r.income == income) r,
          ];
          if (items.isEmpty) return const [];
          // 本月合計, the days let go left out.
          final monthly = RecurringTotals(
            scope.book,
            today: scope.today,
          ).thisMonth(income: income);
          return [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.s1,
                Space.s4,
                Space.s1,
                Space.s2,
              ),
              child: Row(
                children: [
                  Text(
                    income ? Words.income : Words.expense,
                    style: _sectionTitle,
                  ),
                  const SizedBox(width: Space.s2),
                  // Wraps under itself at large text rather than running
                  // past the edge.
                  Expanded(
                    child: Text(
                      RecurringWords.sideCount(
                        items.length,
                        scope.shown.money(monthly),
                      ),
                      textAlign: TextAlign.end,
                      style: mutedSmall,
                    ),
                  ),
                ],
              ),
            ),
            for (final r in items) ...[
              RecurringRow(
                scope: scope,
                item: r,
                onTap: () => scope.edit(context, item: r),
              ),
              const SizedBox(height: Space.s2),
            ],
          ];
        }

        return _SubPage(
          scope: scope,
          title: RecurringWords.manageTitle,
          actions: [
            HeaderButton(
              glyph: Glyph.add,
              label: Words.add,
              onTap: () => scope.edit(context),
            ),
          ],
          children: [...side(false), ...side(true)],
        );
      },
    );
  }
}

/// 訂閱與固定支出: what the fixed spending comes to a year and a month,
/// a bar of each item's share, and each item's year, month and share,
/// the dearest first.
class RecurringSubscriptions extends StatelessWidget {
  const RecurringSubscriptions({super.key, required this.scope});

  final RecurringScope scope;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The items, what they booked (an item edited from its row), their
      // accounts and categories, the rates their year is valued at and
      // 隱藏金額 (R87-2), as 管理 and 已暫停 do.
      listenable: scope.watch(market: true),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final totals = RecurringTotals(scope.book, today: scope.today);
    final rows = totals.yearlyRows;
    final total = totals.yearly;
    // Spending in a currency with no rate yet counts nothing, and is left
    // out of the rows; said, so they are not missed (review 83 R83-4).
    final waiting = totals.unrated.where((r) => !r.income).length;
    return _SubPage(
      scope: scope,
      title: RecurringWords.subscriptionsTitle,
      children: [
        if (rows.isEmpty)
          EmptyState(
            glyph: Glyph.subscription,
            color: ToolColors.recurring,
            message: waiting > 0
                ? RecurringWords.unrated(waiting)
                : RecurringWords.noFixedSpending,
          )
        else ...[
          ..._yearTotal(rows, total),
          if (waiting > 0)
            Text(RecurringWords.unrated(waiting), style: mutedSmall),
          const Padding(
            padding: EdgeInsets.fromLTRB(
              Space.s1,
              Space.s4,
              Space.s1,
              Space.s2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(RecurringWords.eachYear, style: _sectionTitle),
                ),
                SizedBox(width: Space.s2),
                Text(RecurringWords.byAmount, style: mutedSmall),
              ],
            ),
          ),
          for (final (item, yearly) in rows) ...[
            RecurringRow(
              scope: scope,
              item: item,
              onTap: () => scope.edit(context, item: item),
              lines: [
                RecurringWords.aYear(scope.shown.money(yearly)),
                RecurringWords.aMonthAndShare(
                  scope.shown.money(perMonth(yearly)),
                  wholePercent(yearly, total),
                ),
              ],
              spokenLines: [
                RecurringWords.aYear(
                  scope.shown.spoken(yearly, sense: AmountSense.plain),
                ),
                RecurringWords.aMonthAndShare(
                  scope.shown.spoken(
                    perMonth(yearly),
                    sense: AmountSense.plain,
                  ),
                  wholePercent(yearly, total),
                ),
              ],
            ),
            const SizedBox(height: Space.s2),
          ],
        ],
      ],
    );
  }

  /// 一年下來: what [rows] cost in a year together and a month on average,
  /// and each one's share of [total] as a bar in its colour.
  List<Widget> _yearTotal(List<(Recurring, int)> rows, int total) => [
    const Text(
      RecurringWords.yearTotal,
      style: TextStyle(fontSize: TextSize.body, fontWeight: FontWeight.w700),
    ),
    Text(
      scope.shown.money(total),
      style: const TextStyle(
        fontSize: TextSize.hero,
        fontWeight: FontWeight.w800,
      ),
    ),
    Text(
      RecurringWords.monthAverage(scope.shown.money(perMonth(total))),
      style: mutedSmall,
    ),
    const SizedBox(height: Space.s4),
    // Rows worth nothing are left out ([yearlyCosts]); guarded all the
    // same, as the bar shares out [total].
    if (total > 0)
      ClipRRect(
        borderRadius: BorderRadius.circular(Radii.small),
        child: SizedBox(
          height: 12,
          child: Row(
            children: [
              for (final (i, (item, yearly)) in rows.indexed) ...[
                if (i > 0) const SizedBox(width: Space.half),
                Expanded(
                  flex: (yearly * 1000 ~/ total).clamp(1, 1000),
                  child: ColoredBox(
                    color: scope.markOf(item).$2,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
  ];
}

/// 已暫停: what pausing means, then each paused item in grey with 恢復.
class RecurringPaused extends StatelessWidget {
  const RecurringPaused({super.key, required this.scope});

  final RecurringScope scope;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // As the active items above.
      listenable: scope.watch(market: true),
      builder: (context, _) {
        final paused = [
          for (final r in scope.book.items)
            if (!r.active) r,
        ];
        return _SubPage(
          scope: scope,
          title: StatusWords.paused,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(Space.s1, 0, Space.s1, Space.s4),
              child: Text(RecurringWords.pausedHint, style: mutedSmall),
            ),
            if (paused.isEmpty)
              const EmptyState(
                glyph: Glyph.cycleCalendar,
                color: ToolColors.recurring,
                message: RecurringWords.nonePaused,
              )
            else
              for (final r in paused) ...[
                RecurringRow(
                  scope: scope,
                  item: r,
                  grey: true,
                  onTap: () => scope.edit(context, item: r),
                  trailing: FilledButton(
                    onPressed: () => scope.looks.refusalShown(
                      context,
                      () => scope.book.resume(r),
                    ),
                    style: solidButton(
                      AppColors.white,
                      ink: AppColors.accent,
                      minimumSize: Size(0, Space.target),
                      radius: Radii.medium,
                      padding: const EdgeInsets.symmetric(horizontal: Space.s3),
                    ),
                    child: const Text(
                      Words.unarchive,
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: Space.s2),
              ],
          ],
        );
      },
    );
  }
}

/// A heading over a group of items, such as 支出 or 每一項一年多少.
const _sectionTitle = TextStyle(
  fontSize: TextSize.title,
  fontWeight: FontWeight.w800,
);
