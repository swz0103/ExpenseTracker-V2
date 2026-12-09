import 'package:core/time/utc_days.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/month_grid.dart';
import 'package:design/motion.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry;

import '../calc/period_status.dart';
import '../calc/recurring_schedule.dart';
import '../calc/recurring_totals.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../model/words.dart';
import 'period_look.dart';
import 'recurring_looks.dart';

/// The grey of a day with several items, or with all of them booked.
const _busyDay = AppColors.surface;

// The month as a calendar and the items of the day chosen.

/// The month as a white calendar: day numbers on one line, a fixed slot
/// under each for its mark, dots or tick, and 到期 under a day due.
class RecurringCalendar extends StatelessWidget {
  const RecurringCalendar({
    super.key,
    required this.scope,
    required this.year,
    required this.month,
    required this.plan,
    required this.chosen,
    required this.onPick,
  });

  final RecurringScope scope;
  final int year;
  final int month;
  final Map<int, List<Due>> plan;
  final int? chosen;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final today = scope.today;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s2,
        Space.s3,
        Space.s2,
        Space.s2,
      ),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
      ),
      child: MonthGrid(
        year: year,
        month: month,
        sixWeeks: false,
        // A day due is taller by its 到期: the others sit at the top.
        top: true,
        gap: Space.s2,
        weekdayStyle: const TextStyle(
          fontSize: TextSize.caption,
          color: AppColors.muted,
          fontWeight: FontWeight.w700,
        ),
        day: (d) => _dayCell(context, d, today),
      ),
    );
  }

  /// A day's fill: solid in its one item's colour on the light theme, a
  /// deep tint of it on the dark one, as an account's card, not a pale
  /// block; grey with several items; none without.
  static BoxDecoration? _fillOf(
    Color color, {
    required bool single,
    required bool busy,
  }) {
    if (single) {
      return Shade.dark
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.medium),
              color: tintOf(color, 0.34),
            )
          : BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.medium),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // Exception to words on a fill: white mixed in, not words.
                colors: [Color.lerp(color, AppColors.onSolid, 0.15)!, color],
              ),
            );
    }
    if (!busy) return null;
    return BoxDecoration(
      color: _busyDay,
      borderRadius: BorderRadius.circular(Radii.medium),
    );
  }

  Widget _dayCell(BuildContext context, int d, DateTime today) {
    final day = DateTime.utc(year, month, d);
    final todayDay = dayOf(today);
    final isToday = day == todayDay;
    final past = day.isBefore(todayDay);
    final items = plan[d] ?? const <Due>[];
    final allBooked = items.isNotEmpty && items.every((x) => x.settled);
    final due = items.any((x) => x.dueOn(todayDay));
    // Nothing left to do: booked, let go, or not asked for (R87-1).
    final quiet = items.every((x) => !x.open);
    final single = items.length == 1 && !quiet;
    final (glyph, color) = single
        ? scope.markOf(items.first.item)
        : (Glyph.other, AppColors.muted);
    final isChosen = d == chosen;
    final fill = _fillOf(color, single: single, busy: items.isNotEmpty);
    final onColor = single && !Shade.dark ? wordsOn(color) : AppColors.ink;
    final number = _number(
      d,
      today: isToday,
      ink: single
          ? onColor
          : past && items.isEmpty
          ? AppColors.faint
          : AppColors.ink,
    );
    final slot = _slot(
      items,
      allBooked: allBooked,
      single: single,
      glyph: glyph,
      color: color,
    );
    return ReadAsButton(
      selected: isChosen,
      label:
          [
            RecurringWords.dayLabel(
              month,
              d,
              year: year == todayDay.year ? null : year,
            ),
            if (items.isNotEmpty) countOf(items.length, CountUnit.entries),
          ].join(RecurringWords.separator) +
          (due ? RecurringWords.separator + StatusWords.due : ''),
      onTap: () => onPick(d),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onPick(d),
        child: Padding(
          padding: const EdgeInsets.all(Space.half),
          child: Column(
            children: [
              _ring(
                context,
                chosen: isChosen,
                edge: single ? deepOf(color) : AppColors.accent,
                fill: fill,
                number: number,
                slot: slot,
              ),
              // 到期 under a day due, as tall as its letters (a fixed box
              // cut their bottom off); a week with none takes no room for it.
              if (due)
                const Text(
                  StatusWords.due,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: TextSize.tiny,
                    fontWeight: FontWeight.w800,
                    color: AppColors.negative,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Day [d]'s number in [ink], or on the accent's circle when it is
  /// [today].
  static Widget _number(int d, {required bool today, required Color ink}) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: today
          ? const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle)
          : null,
      child: Text(
        '$d',
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: TextSize.small,
          fontWeight: FontWeight.w800,
          color: today ? AppColors.onAccent : ink,
        ),
      ),
    );
  }

  /// What sits under a day's number: a tick when all its [items] are
  /// booked, the one item's mark, a dot for each of the first three, or
  /// nothing.
  Widget _slot(
    List<Due> items, {
    required bool allBooked,
    required bool single,
    required Glyph glyph,
    required Color color,
  }) {
    if (allBooked) {
      return const GlyphIcon(Glyph.check, size: 14, color: AppColors.muted);
    }
    if (single) {
      return GlyphIcon(
        glyph,
        size: 16,
        color: Shade.dark ? color : wordsOn(color),
        tinted: false,
      );
    }
    if (items.isEmpty) return const SizedBox();
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final x in items.take(3))
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: x.open ? scope.markOf(x.item).$2 : AppColors.faint,
              shape: BoxShape.circle,
            ),
          ),
      ],
    );
  }

  /// A day's block: its [number] over its [slot] on its [fill], inside a
  /// ring in [edge] when [chosen].
  Widget _ring(
    BuildContext context, {
    required bool chosen,
    required Color edge,
    required BoxDecoration? fill,
    required Widget number,
    required Widget slot,
  }) {
    // Every day keeps the room of the ring, so the chosen one is as large
    // as the rest and the row stays even.
    return AnimatedContainer(
      duration: Motion.of(context, Motion.short4),
      padding: const EdgeInsets.all(Space.half),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.large),
        border: Border.all(color: chosen ? edge : AppColors.none, width: 2.5),
      ),
      child: Container(
        height: 46,
        decoration:
            fill ??
            BoxDecoration(
              color: chosen ? AppColors.selected : null,
              borderRadius: BorderRadius.circular(Radii.medium),
            ),
        padding: const EdgeInsets.only(top: Space.half),
        child: Column(
          children: [
            number,
            SizedBox(
              height: Space.s4,
              child: Center(child: slot),
            ),
          ],
        ),
      ),
    );
  }
}

/// The chosen day: its date and how far off, then its items as cards
/// (side by side to slide through when several), or a line to add one.
class RecurringDayItems extends StatefulWidget {
  const RecurringDayItems({
    super.key,
    required this.scope,
    required this.day,
    required this.items,
    required this.onBook,
    required this.onEdit,
    required this.onOpen,
    required this.onAdd,
  });

  final RecurringScope scope;
  final DateTime day;
  final List<Due> items;

  /// 入帳 pressed on an item's period: the item and the day it falls on.
  final void Function(Recurring item, DateTime day) onBook;
  final ValueChanged<Recurring> onEdit;
  final ValueChanged<Entry> onOpen;
  final VoidCallback onAdd;

  @override
  State<RecurringDayItems> createState() => _DayItemsState();
}

class _DayItemsState extends State<RecurringDayItems> {
  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final today = scope.today;
    final todayDay = dayOf(today);
    final day = widget.day;
    final items = widget.items;
    final away = day.difference(todayDay).inDays;
    // Nothing left to do: each item booked, let go or not asked for. Its
    // header says so, not how long ago nor what it comes to (R90-4).
    final quiet = items.isNotEmpty && items.every((x) => !x.open);
    final settled = [
      for (final x in items)
        if (x.settled) x.statusOn(todayDay),
    ];
    final overdue = items.any((x) => x.open) && away < 0;
    final totals = RecurringTotals(scope.book, today: scope.today);
    String? sum(bool income) =>
        items.any((x) => x.asked && !x.skipped && x.item.income == income)
        ? scope.shown.money(totals.onDay(items, income: income))
        : null;
    final when = away == 0
        ? Words.today
        : away > 0
        ? RecurringWords.daysAhead(away)
        : RecurringWords.daysPast(-away);
    final right = items.isEmpty
        ? (away > 0 ? RecurringWords.daysAhead(away) : '')
        : quiet
        ? (settled.isEmpty
              ? RecurringWords.nothingToBook
              : settledDayWords(settled))
        : overdue
        ? when
        : items.length > 1
        ? RecurringWords.dayFigures(when, spent: sum(false), income: sum(true))
        : when;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s1),
          child: Row(
            children: [
              Text(
                formatMEd(day),
                style: const TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                right,
                style: TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                  color: overdue ? AppColors.negative : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.s2),
        if (items.isEmpty)
          Row(
            children: [
              const Padding(
                padding: EdgeInsets.only(left: Space.s1),
                child: Text(RecurringWords.nothingThatDay, style: mutedText),
              ),
              const Spacer(),
              TextButton(
                onPressed: widget.onAdd,
                style: wordButton(
                  AppColors.accent,
                  minimumSize: Size(0, Space.target),
                ),
                child: const Text(
                  RecurringWords.addOnDay,
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          )
        else
          for (final (i, x) in items.indexed) ...[
            if (i > 0) const SizedBox(height: Space.s2),
            _itemCard(x, todayDay),
          ],
      ],
    );
  }

  /// The item's name over its line, read in the card's label already.
  static Widget _itemWords(
    String name,
    String line,
    Color color, {
    required bool due,
  }) => ExcludeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w800,
            color: deepOf(color),
          ),
        ),
        Text(
          line,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: TextSize.caption,
            color: due ? AppColors.negative : AppColors.muted,
            fontWeight: due ? FontWeight.w800 : FontWeight.w400,
          ),
        ),
      ],
    ),
  );

  /// A small button at a row's end: 入帳, 略過 or 恢復.
  Widget _rowButton(
    String label,
    Color fill,
    VoidCallback onPressed, {
    Color? ink,
    Key? key,
  }) => FilledButton(
    key: key,
    onPressed: onPressed,
    style: solidButton(
      fill,
      ink: ink,
      minimumSize: Size(0, Space.target),
      radius: Radii.medium,
      padding: const EdgeInsets.symmetric(horizontal: Space.s4),
    ),
    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
  );

  Widget _itemCard(Due x, DateTime todayDay) {
    final scope = widget.scope;
    final item = x.item;
    final booked = x.booked;
    final (glyph, markColor) = scope.markOf(item);
    final skipped = x.skipped;
    final color = x.open ? markColor : AppColors.faint;
    final status = x.statusOn(todayDay);
    final due = x.dueOn(todayDay);
    final words = recurringLook(status).words;
    final away = x.day.difference(todayDay).inDays;
    final account = scope.book.accountOf(item.account).name;
    final line = switch (status) {
      // Before the first month the book asks for: nothing reminds of it
      // or books it.
      _ when !x.asked && !x.settled => '$account · ${RecurringWords.notAsked}',
      RecurringPeriodStatus.skipped => RecurringWords.notAgain(words),
      RecurringPeriodStatus.booked =>
        '$words · ${formatDay(booked!.date, today: todayDay)}',
      RecurringPeriodStatus.due => '$account · $words',
      _ =>
        '$account · ${away == 0 ? Words.today : RecurringWords.daysAhead(away)}',
    };
    final amount = Text(
      '${item.income ? '+' : ''}${scope.amountOf(item)}',
      semanticsLabel: scope.spokenOf(item),
      style: TextStyle(
        fontSize: TextSize.title,
        fontWeight: FontWeight.w800,
        color: item.income && booked == null
            ? AppColors.positive
            : AppColors.ink,
      ),
    );
    final row = Row(
      children: [
        x.open
            ? SquareIcon(glyph, color, size: IconTile.row)
            : Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(Radii.medium),
                ),
                alignment: Alignment.center,
                child: GlyphIcon(glyph, size: 20, color: AppColors.muted),
              ),
        const SizedBox(width: Space.s3),
        Expanded(child: _itemWords(item.name, line, color, due: due)),
        const SizedBox(width: Space.s2),
        amount,
        if (due) ...[
          const SizedBox(width: Space.s2),
          _rowButton(
            RecurringWords.book,
            markColor,
            () => widget.onBook(item, x.day),
          ),
        ] else if (skipped) ...[
          const SizedBox(width: Space.s2),
          _rowButton(
            Words.unarchive,
            AppColors.white,
            ink: AppColors.accent,
            () => scope.looks.refusalShown(
              context,
              () => scope.book.unskip(item, x.day),
            ),
          ),
        ] else if (booked != null) ...[
          const SizedBox(width: Space.s2),
          const GlyphIcon(Glyph.check, size: 20, color: AppColors.muted),
        ],
      ],
    );
    return ColorCard(
      controlsInside: true,
      color: color,
      amount: 0.16,
      radius: Radii.large,
      onTap: () => booked == null ? widget.onEdit(item) : widget.onOpen(booked),
      label: [
        item.name,
        line.replaceAll(' · ', RecurringWords.separator),
      ].join(RecurringWords.separator),
      padding: const EdgeInsets.all(Space.s2),
      child: due
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                row,
                // 略過 on a line of its own, under 入帳: a narrow phone keeps
                // the name and the amount whole (review 47 1).
                const SizedBox(height: Space.s1),
                _rowButton(
                  RecurringWords.skipDay,
                  AppColors.white,
                  ink: AppColors.accent,
                  key: Keys.recurringSkip(item.id, x.day),
                  () {
                    final said = scope.looks.refusalShown(
                      context,
                      () => scope.book.skip(item, x.day),
                    );
                    if (said) {
                      showNote(
                        context,
                        RecurringWords.skipped(StatusWords.skipped, x.day),
                      );
                    }
                  },
                ),
              ],
            )
          : row,
    );
  }
}
