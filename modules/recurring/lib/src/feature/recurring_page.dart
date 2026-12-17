import 'package:core/time/month_arithmetic.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show EntryType;
import 'package:shell/book.dart' show PageKey;

import '../calc/recurring_schedule.dart';
import '../calc/recurring_totals.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../model/words.dart';
import 'recurring_calendar.dart';
import 'recurring_looks.dart';
import 'recurring_rows.dart' show RecurringFigureCell;

/// 定期交易: the month in big words, a calendar of what falls due on
/// which day (one item: the day in its colour with its mark; several:
/// grey with a dot each; booked: grey with a tick; due: 到期 under it),
/// the chosen day's items as cards, and three small cells: what is still
/// to come this month, 訂閱與固定支出 and 已暫停. Opens on the next day
/// with something to book.
class RecurringPage extends StatefulWidget {
  const RecurringPage({super.key, required this.scope});

  final RecurringScope scope;

  @override
  State<RecurringPage> createState() => _RecurringPageState();
}

class _RecurringPageState extends State<RecurringPage> {
  /// Opens one of 定期交易's own pages.
  void _view(PageKey page) => scope.nav.open(page);

  late var _month = _now;

  /// The day chosen; null for the month's first with something.
  int? _day;

  RecurringScope get scope => widget.scope;

  (int, int) get _now => (scope.today.year, scope.today.month);

  void _step(int by) => setState(() {
    _month = shiftMonth(_month.$1, _month.$2, by);
    _day = null;
  });

  /// Opens the composer on [item]'s booking of [day], the day pressed
  /// (D66).
  /// The composer takes its kind from the draft.
  void _book(Recurring item, DateTime day) => scope.nav.compose(
    type: EntryType.expense,
    draft: scope.book.booking(item, day: day),
  );

  Future<void> _edit({Recurring? item, DateTime? on}) =>
      scope.edit(context, item: item, on: on);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The rates too: its sums are worth NT$ at today's rate (R87-3).
      listenable: scope.watch(market: true),
      builder: (context, _) {
        final (year, month) = _month;
        final today = scope.today;
        final plan = monthPlan(scope.book, year, month);
        final day = _day ?? firstShown(plan, today, year, month);
        final current = _month == _now;
        final header = CenterHeader(
          RecurringWords.title,
          onBack: scope.nav.back,
          actions: [
            HeaderButton(
              glyph: Glyph.list,
              label: RecurringWords.manage,
              onTap: () => _view(RecurringPages.manage),
            ),
            HeaderButton(glyph: Glyph.add, label: Words.add, onTap: _edit),
          ],
        );
        if (scope.book.items.isEmpty) return _empty(header);
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: header,
          children: [
            _MonthBar(
              title: RecurringWords.month(month, year: _yearShown(year)),
              current: current,
              onToday: () => setState(() {
                _month = _now;
                _day = null;
              }),
              onStep: _step,
            ),
            const SizedBox(height: Space.s2),
            RecurringCalendar(
              scope: scope,
              year: year,
              month: month,
              plan: plan,
              chosen: day,
              onPick: (d) => setState(() => _day = d),
            ),
            if (day != null) ...[
              const SizedBox(height: Space.s4),
              RecurringDayItems(
                scope: scope,
                day: DateTime.utc(year, month, day),
                items: plan[day] ?? const [],
                onBook: _book,
                onEdit: (item) => _edit(item: item),
                onOpen: scope.nav.showEntry,
                onAdd: () => _edit(on: DateTime.utc(year, month, day)),
              ),
            ],
            const SizedBox(height: Space.s4),
            _cells(plan, year: year, month: month, current: current),
          ],
        );
      },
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
        onAction: _edit,
      ),
    ],
  );

  /// [year], when the month shown is not of this year (R90-5).
  int? _yearShown(int year) => year == scope.today.year ? null : year;

  /// The three cells under the calendar: what is still to be spent in
  /// [month] of [plan], 固定支出/年 and 已暫停.
  Widget _cells(
    Map<int, List<Due>> plan, {
    required int year,
    required int month,
    required bool current,
  }) {
    final paused = [
      for (final r in scope.book.items)
        if (!r.active) r,
    ];
    final totals = RecurringTotals(scope.book, today: scope.today);
    final toCome = totals.toCome(plan);
    final yearly = totals.yearly;
    final unrated = totals.unrated.length;
    final toComeWords = scope.shown.money(toCome);
    final yearlyWords = scope.shown.money(yearly);
    // One to a row when a figure would not fit its third, as with large
    // text on a small phone, rather than broken over two lines.
    final grid = CardGrid(
      columns: 3,
      gap: 8,
      fit: FigureFit(
        [toComeWords, yearlyWords],
        RecurringFigureCell.figureStyle,
        across: RecurringFigureCell.across,
      ),
      [
        RecurringFigureCell(
          label: current
              ? RecurringWords.notYetTaken
              : RecurringWords.takenIn(month, year: _yearShown(year)),
          value: toComeWords,
        ),
        RecurringFigureCell(
          label: RecurringWords.yearlyCell,
          value: yearlyWords,
          onTap: () => _view(RecurringPages.subscriptions),
        ),
        RecurringFigureCell(
          label: RecurringWords.opens(StatusWords.paused),
          value: countOf(paused.length, CountUnit.items),
          onTap: () => _view(RecurringPages.paused),
        ),
      ],
    );
    if (unrated == 0) return grid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        grid,
        const SizedBox(height: Space.s2),
        // Review 67 5: what the sums above leave out.
        Text(RecurringWords.unrated(unrated), style: mutedSmall),
      ],
    );
  }
}

/// The top of 定期交易: the month in big words, 回到今天 when another
/// month is shown, and the arrows to the month before and after.
class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.title,
    required this.current,
    required this.onToday,
    required this.onStep,
  });

  /// The month shown, with its year when not this year.
  final String title;

  /// Whether the month shown is this month, when 回到今天 is not needed.
  final bool current;
  final VoidCallback onToday;

  /// Moves the month shown by a month back (-1) or forward (1).
  final void Function(int by) onStep;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: TextSize.big,
            fontWeight: FontWeight.w800,
          ),
        ),
        const Spacer(),
        if (!current)
          TextButton(
            onPressed: onToday,
            style: wordButton(
              AppColors.accent,
              fill: AppColors.selected,
              minimumSize: Size(0, Space.target),
              radius: Radii.largeIncreased,
            ),
            child: const Text(
              RecurringWords.backToToday,
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        for (final (glyph, label, by) in const [
          (Glyph.back, Words.previousMonth, -1),
          (Glyph.next, Words.nextMonth, 1),
        ])
          Padding(
            padding: const EdgeInsets.only(left: Space.s2),
            child: Material(
              color: AppColors.surface,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: label,
                onPressed: () => onStep(by),
                icon: GlyphIcon(glyph, size: 20),
              ),
            ),
          ),
      ],
    );
  }
}
