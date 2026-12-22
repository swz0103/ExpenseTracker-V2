import 'package:core/time/utc_days.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show EntryType;

import '../calc/recurring_schedule.dart';
import '../calc/recurring_totals.dart';
import '../model/words.dart';
import 'recurring_looks.dart';
import 'recurring_rows.dart';
import 'recurring_settled.dart';

/// A month of 定期交易: 接下來 N 筆, its days still to book down one line
/// with 略過 and 入帳 on what can be done now, and one line for what is
/// done with, which opens ([RecurringSettled]).
class RecurringMonth extends StatefulWidget {
  const RecurringMonth({
    super.key,
    required this.scope,
    required this.month,
    required this.plan,
    required this.totals,
    required this.onMonth,
  });

  final RecurringScope scope;
  final (int, int) month;

  /// What falls due in [month] ([monthPlan]).
  final Map<int, List<Due>> plan;
  final RecurringTotals totals;

  /// Shows another month.
  final ValueChanged<(int, int)> onMonth;

  @override
  State<RecurringMonth> createState() => _RecurringMonthState();
}

class _RecurringMonthState extends State<RecurringMonth> {
  RecurringScope get scope => widget.scope;

  /// Opens the composer on [x]'s booking of its day, the day pressed
  /// (D66). The composer takes its kind from the draft.
  void _book(Due x) => scope.nav.compose(
    type: EntryType.expense,
    draft: scope.book.booking(x.item, day: x.day),
  );

  /// Lets [x] go, told with 復原.
  void _skip(Due x) {
    final looks = scope.looks;
    final done = looks.refusalShown(
      context,
      () => scope.book.skip(x.item, x.day),
    );
    if (!done) return;
    final messenger = ScaffoldMessenger.of(context);
    showUndo(
      context,
      RecurringWords.skipped(StatusWords.skipped, x.item.name, x.day),
      () {
        // The item as it is by then, which the note may outlive: what is
        // saved back is the whole item, so an old one would undo more.
        for (final now in scope.book.items) {
          if (now.id != x.item.id) continue;
          // The page may be gone too; the note is still there.
          looks.refusalShown(
            mounted ? context : messenger.context,
            () => scope.book.unskip(now, x.day),
          );
          return;
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = dayOf(scope.today);
    final now = (today.year, today.month);
    final agenda = MonthAgenda(widget.plan);
    final waiting = widget.month == now
        ? earlierMonthWaiting(scope.book, today)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          _title(agenda, now),
          trailing: widget.month == now
              ? null
              : TextButton(
                  onPressed: () => widget.onMonth(now),
                  style: wordButton(
                    deepOf(ToolColors.recurring),
                    fill: tintOf(ToolColors.recurring, 0.16),
                    minimumSize: const Size(0, Controls.button),
                    radius: Radii.largeIncreased,
                  ),
                  child: const Text(
                    RecurringWords.backToToday,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
        ),
        if (waiting != null) ...[
          _EarlierWaiting(
            month: monthWord(waiting.$1, waiting.$2, today: today),
            onTap: () => widget.onMonth(waiting),
          ),
          const SizedBox(height: Space.s3),
        ],
        ..._days(agenda, today),
        if (!agenda.nothingSettled) ...[
          if (agenda.open.isNotEmpty) const SizedBox(height: Space.s4),
          RecurringSettled(scope: scope, agenda: agenda, totals: widget.totals),
        ],
      ],
    );
  }

  /// What is over the days: how many are left, or that none is.
  String _title(MonthAgenda agenda, (int, int) now) {
    final left = agenda.open.length;
    if (left == 0) {
      if (agenda.booked.isNotEmpty || agenda.skipped.isNotEmpty) {
        return RecurringWords.allDone;
      }
      return agenda.notAsked.isEmpty
          ? RecurringWords.nothingThisMonth
          : RecurringWords.noneToBook;
    }
    final (year, month) = widget.month;
    final past = year < now.$1 || (year == now.$1 && month < now.$2);
    return past
        ? RecurringWords.notBooked(left)
        : RecurringWords.comingUp(left);
  }

  /// The days still to book, each under its heading, the line running
  /// down through them all.
  List<Widget> _days(MonthAgenda agenda, DateTime today) {
    final days = agenda.openDays;
    return [
      for (final MapEntry(key: day, value: items) in days.entries) ...[
        _DayHeading(
          day: day,
          today: today,
          first: day == days.keys.first,
          figures: items.length < 2 ? null : _sums(items, scope.shown.money),
          spoken: items.length < 2 ? null : _sums(items, _said),
        ),
        for (final (i, x) in items.indexed)
          RecurringDayRow(
            scope: scope,
            due: x,
            today: today,
            above: i > 0 || day != days.keys.first,
            below: i < items.length - 1 || day != days.keys.last,
            onTap: () => scope.edit(context, item: x.item),
            actions: agenda.offers(x, today, next: scope.book.nextDate)
                ? (skip: () => _skip(x), book: () => _book(x))
                : null,
          ),
      ],
    ];
  }

  String _said(int amount) =>
      scope.shown.spoken(amount, sense: AmountSense.plain);

  /// What a day's several [items] come to, spending and income apart
  /// (R87-4), each written by [write].
  String _sums(List<Due> items, String Function(int amount) write) {
    String? sum(bool income) => items.any((x) => x.item.income == income)
        ? write(widget.totals.onDay(items, income: income))
        : null;
    return RecurringWords.dayFigures(spent: sum(false), income: sum(true));
  }
}

/// A day over its rows: how far off it is and its date, and what it comes
/// to when it has several; beside them, the line from the day before.
class _DayHeading extends StatelessWidget {
  const _DayHeading({
    required this.day,
    required this.today,
    required this.first,
    required this.figures,
    required this.spoken,
  });

  final DateTime day;
  final DateTime today;
  final bool first;
  final String? figures;

  /// [figures] as a screen reader says them.
  final String? spoken;

  @override
  Widget build(BuildContext context) {
    final away = day.difference(today).inDays;
    final when = switch (away) {
      0 => Words.today,
      1 => Words.tomorrow,
      > 1 => RecurringWords.daysAhead(away),
      _ => RecurringWords.daysPast(-away),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: IconTile.row,
            child: first
                ? null
                : const Center(
                    child: SizedBox(
                      width: 2,
                      height: double.infinity,
                      child: ColoredBox(color: AppColors.line),
                    ),
                  ),
          ),
          const SizedBox(width: Space.s2),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: Space.s1,
                right: Space.s1,
                top: first ? 0 : Space.s3,
                bottom: Space.half,
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.s2,
                children: [
                  Semantics(
                    header: true,
                    child: Text.rich(
                      TextSpan(
                        text: when,
                        style: TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w800,
                          color: away < 0
                              ? deepOf(AppColors.negative)
                              : AppColors.ink,
                        ),
                        children: [
                          TextSpan(
                            text: '  ${formatMEd(day)}',
                            style: mutedSmall.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (figures case final figures?)
                    KeepFigures(
                      child: Text(
                        figures,
                        semanticsLabel: spoken,
                        style: mutedSmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Told over this month's days when an earlier month still has one to
/// book; a tap goes to it.
class _EarlierWaiting extends StatelessWidget {
  const _EarlierWaiting({required this.month, required this.onTap});

  final String month;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(AppColors.negative);
    final style = TextStyle(
      fontSize: TextSize.body,
      fontWeight: FontWeight.w700,
      color: ink,
    );
    return ColorCard(
      color: AppColors.negative,
      amount: 0.12,
      radius: Radii.large,
      onTap: onTap,
      label: RecurringWords.rowLabel(RecurringWords.earlierWaiting, month, ''),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s3,
        vertical: Space.s2,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.s8),
        child: Row(
          children: [
            Expanded(child: Text(RecurringWords.earlierWaiting, style: style)),
            const SizedBox(width: Space.s2),
            Text(month, style: style),
            const SizedBox(width: Space.s1),
            GlyphIcon(Glyph.next, size: 16, color: ink),
          ],
        ),
      ),
    );
  }
}
