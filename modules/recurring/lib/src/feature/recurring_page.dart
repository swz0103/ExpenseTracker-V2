import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../calc/recurring_schedule.dart';
import '../calc/recurring_totals.dart';
import '../calc/subscriptions.dart' show perMonth;
import '../model/words.dart';
import 'recurring_items.dart';
import 'recurring_looks.dart';
import 'recurring_month.dart';

/// The tabs of 定期交易: the month shown, every running item, and the
/// paused ones.
enum RecurringTab { month, items, paused }

/// 定期交易 on one page (2026-12-20): the month, what its fixed spending
/// comes to, how much of it is still to come and what a year of it costs,
/// then the month's days to book ([RecurringMonth]), every item
/// ([RecurringItems]) or the paused ones ([RecurringPaused]).
class RecurringPage extends StatefulWidget {
  const RecurringPage({
    super.key,
    required this.scope,
    this.tab = RecurringTab.month,
  });

  final RecurringScope scope;

  /// The tab it opens on.
  final RecurringTab tab;

  @override
  State<RecurringPage> createState() => _RecurringPageState();
}

class _RecurringPageState extends State<RecurringPage> {
  late var _tab = widget.tab;
  late var _month = _now;

  RecurringScope get scope => widget.scope;

  (int, int) get _now => (scope.today.year, scope.today.month);

  void _showMonth((int, int) month) => setState(() => _month = month);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The rates too: its sums are worth NT$ at today's rate (R87-3).
    listenable: scope.watch(market: true),
    builder: (context, _) {
      final header = CenterHeader(
        RecurringWords.title,
        onBack: scope.nav.back,
        actions: [_add(context)],
      );
      if (scope.book.items.isEmpty) return _empty(header);
      final (year, month) = _month;
      final plan = monthPlan(scope.book, year, month);
      final totals = RecurringTotals(scope.book, today: scope.today);
      final unrated = totals.unrated.length;
      final paused = [
        for (final r in scope.book.items)
          if (!r.active) r,
      ];
      final monthName = monthWord(year, month, today: scope.today);
      return SidewaysSteps(
        onPrevious: MonthSwitch.step(_month, -1, _showMonth),
        onNext: MonthSwitch.step(_month, 1, _showMonth),
        child: HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: header,
          children: [
            MonthSwitch(month: _month, now: _now, onChanged: _showMonth),
            _figures(plan, totals, monthName),
            if (unrated > 0)
              // Review 67 5: what the sums above leave out.
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s2),
                child: Sentence(
                  RecurringWords.unrated(unrated),
                  style: mutedSmall,
                ),
              ),
            const SizedBox(height: Space.s2),
            Segments(
              labels: [
                monthName,
                RecurringWords.allItems,
                RecurringWords.pausedTab(StatusWords.paused, paused.length),
              ],
              selected: _tab.index,
              onChanged: (i) => setState(() => _tab = RecurringTab.values[i]),
              selectedColor: deepOf(ToolColors.recurring),
            ),
            switch (_tab) {
              RecurringTab.month => RecurringMonth(
                // Another month opens with its own line folded or not.
                key: ValueKey(_month),
                scope: scope,
                month: _month,
                plan: plan,
                totals: totals,
                onMonth: _showMonth,
              ),
              RecurringTab.items => RecurringItems(
                scope: scope,
                plan: plan,
                totals: totals,
                monthName: monthName,
              ),
              RecurringTab.paused => RecurringPaused(
                scope: scope,
                paused: paused,
              ),
            },
          ],
        ),
      );
    },
  );

  /// ＋新增 at the top right; ＋ alone when the phone's text is large, so
  /// the title keeps its room.
  Widget _add(BuildContext context) {
    void add() => scope.edit(context);
    if (largeText(context)) {
      return HeaderButton(glyph: Glyph.add, label: Words.add, onTap: add);
    }
    return TextButton.icon(
      onPressed: add,
      icon: const GlyphIcon(Glyph.add, size: 16),
      label: const Text(Words.add),
      style: wordButton(
        AppColors.ink,
        minimumSize: const Size(0, Controls.button),
      ),
    );
  }

  /// 定期交易 before anything is added: the header over an invitation to
  /// add the first.
  Widget _empty(Widget header) => ListView(
    padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
    children: [
      header,
      EmptyState(
        glyph: Glyph.cycleCalendar,
        color: ToolColors.recurring,
        message: RecurringWords.empty,
        action: RecurringWords.addFirst,
        onAction: () => scope.edit(context),
      ),
    ],
  );

  /// 本月固定支出, 還沒扣 and 一年下來, the first two of the month shown.
  Widget _figures(
    Map<int, List<Due>> plan,
    RecurringTotals totals,
    String monthName,
  ) {
    final shown = scope.shown;
    String entries(int n) => countOf(n, CountUnit.entries);
    String spoken(int n) => shown.spoken(n, sense: AmountSense.plain);
    final fixed = totals.ofMonth(plan, income: false);
    final count = entries(totals.countOfMonth(plan));
    final toCome = totals.toCome(plan);
    final left = totals.countToCome(plan);
    final yearly = totals.yearly;
    final current = _month == _now;
    return FigureColumns([
      FigureColumn(
        label: current ? RecurringWords.thisMonthFixed : RecurringWords.fixed,
        value: shown.money(fixed),
        spoken: spoken(fixed),
        sub: current ? count : RecurringWords.countIn(monthName, count),
      ),
      FigureColumn(
        label: RecurringWords.notYetTaken,
        value: shown.money(toCome),
        spoken: spoken(toCome),
        color: left > 0 ? AppColors.negative : null,
        sub: entries(left),
      ),
      FigureColumn(
        label: RecurringWords.yearTotal,
        value: shown.money(yearly),
        spoken: spoken(yearly),
        sub: RecurringWords.monthAverage(shown.money(perMonth(yearly))),
        onTap: () => setState(() => _tab = RecurringTab.items),
        hint: RecurringWords.seeEachYear,
      ),
    ]);
  }
}
