import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../../core/ledger/ledger.dart';
import '../../../../core/widgets/entry_tile.dart';
import '../../../../core/navigation/nav.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/motion.dart';
import 'package:design/words/words.dart';

import 'package:core/time/utc_days.dart';

/// 今天 (首頁, 2026-12-21): a week of days with a mark for what each holds,
/// and under it the chosen day's records on a line, as 紀錄 lists them;
/// 全部 goes to 紀錄. A swipe across the week goes to the week before or
/// after; to a screen reader, 上一週 and 下一週 are the week's actions.
class DailySection extends StatefulWidget {
  const DailySection({
    super.key,
    required this.ledger,
    required this.nav,
    required this.month,
    required this.onMonth,
    this.onAll,
  });

  final Ledger ledger;
  final Nav nav;

  /// The month the page shows; the week follows it when it changes.
  final (int, int) month;

  /// Tells the page when moving by weeks has reached another month.
  final ValueChanged<(int, int)> onMonth;

  /// Goes to 紀錄, from 全部; none hides it.
  final VoidCallback? onAll;

  @override
  State<DailySection> createState() => _DailySectionState();
}

class _DailySectionState extends State<DailySection> {
  late DateTime _day = widget.ledger.today;

  DateTime get _weekStart => startOfWeek(_day);

  @override
  void didUpdateWidget(DailySection old) {
    super.didUpdateWidget(old);
    final (year, month) = widget.month;
    if (widget.month == old.month || (_day.year, _day.month) == (year, month)) {
      return;
    }
    // Another month was chosen above: the same day of that month, or its
    // last, and never a day still to come.
    final last = monthEnd(year, month).day;
    var day = DateTime.utc(year, month, min(_day.day, last));
    final today = widget.ledger.today;
    if (day.isAfter(today)) day = today;
    _day = day;
  }

  void _moveWeek(int by) {
    final today = widget.ledger.today;
    var next = _day.add(Duration(days: 7 * by));
    if (next.isAfter(today)) next = today;
    setState(() {
      _day = next;
    });
    widget.onMonth((next.year, next.month));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Only what it shows: a change elsewhere leaves it as it is.
      listenable: widget.ledger.watch(const {
        Topic.entries,
        Topic.accounts,
        Topic.categories,
      }),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _daily(),
      ),
    );
  }

  List<Widget> _daily() {
    final ledger = widget.ledger;
    final first = _weekStart;
    final last = first.add(const Duration(days: 6));
    // Exception to as-of-today: the day's list shows 預定 entries marked.
    final entries = ledger.entries.onDay(_day);
    final atToday = !last.isBefore(ledger.today);
    final all = widget.onAll;
    return [
      SectionTitle(
        _day == ledger.today ? Words.today : formatMMMEd(_day),
        trailing: all == null ? null : SmallLink('${Words.all} ›', all),
      ),
      _week(first, atToday),
      const SizedBox(height: Space.s3),
      _DayRecords(
        ledger: ledger,
        entries: entries,
        onTap: widget.nav.showEntry,
        onAdd: () => widget.nav.compose(),
      ),
    ];
  }

  /// The week starting on [first]; a swipe across it goes to the week
  /// before or after (not after when [atToday]).
  Widget _week(DateTime first, bool atToday) => Semantics(
    customSemanticsActions: {
      const CustomSemanticsAction(label: '上一週'): () => _moveWeek(-1),
      if (!atToday)
        const CustomSemanticsAction(label: '下一週'): () => _moveWeek(1),
    },
    child: _swiped(first, atToday),
  );

  Widget _swiped(DateTime first, bool atToday) => GestureDetector(
    onHorizontalDragEnd: (details) {
      final speed = details.primaryVelocity ?? 0.0;
      if (speed.abs() < Motion.flingSpeed) return;
      if (speed < 0 && atToday) return;
      _moveWeek(speed < 0 ? 1 : -1);
    },
    child: AnimatedSwitcher(
      duration: Motion.of(context, Motion.short4),
      // Only the new week shows: two faded strips read as a smear.
      layoutBuilder: (current, previous) => current ?? const SizedBox(),
      child: _WeekStrip(
        key: ValueKey(first),
        ledger: widget.ledger,
        weekStart: first,
        selected: _day,
        month: widget.month.$2,
        onSelect: (day) => setState(() {
          _day = day;
        }),
      ),
    ),
  );
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    super.key,
    required this.ledger,
    required this.weekStart,
    required this.selected,
    required this.month,
    required this.onSelect,
  });

  final Ledger ledger;

  /// The Sunday the week starts on.
  final DateTime weekStart;
  final DateTime selected;
  final int month;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.s1),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          for (var d = 0; d < 7; d++)
            Expanded(child: _dayCell(weekStart.add(Duration(days: d)))),
        ],
      ),
    );
  }

  /// A day: its weekday, its date and a dot for each kind of entry. A
  /// button named with the full date for a screen reader, at least 48 dp
  /// tall; days still to come cannot be chosen.
  Widget _dayCell(DateTime day) {
    final picked = day == selected;
    final future = day.isAfter(ledger.today);
    final outside = day.month != month;
    // Exception to as-of-today: a day's dots show what is written on it, 預定 or
    // not.
    final kinds = {for (final e in ledger.entries.onDay(day)) e.type};
    final dots = [
      if (kinds.contains(EntryType.expense)) AppColors.negative,
      if (kinds.contains(EntryType.income)) AppColors.positive,
      if (kinds.contains(EntryType.transfer)) AppColors.transfer,
      if (kinds.any((k) => k.index >= EntryType.buy.index))
        AppColors.investment,
    ];
    // The chosen day in the app's own colour: solid on the light theme,
    // a deep tint with a ring on the dark one. A day of another month can
    // still be chosen, so it reads (hint); only days to come are faint.
    final ink = picked
        ? chosenInk(AppColors.accent)
        : future
        ? AppColors.faint
        : outside
        ? AppColors.hint
        : AppColors.ink;
    final tap = future ? null : () => onSelect(day);
    return ReadAsButton(
      enabled: !future,
      selected: picked,
      label: kinds.isEmpty ? formatMMMEd(day) : '${formatMMMEd(day)}，有紀錄',
      onTap: tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: Container(
          constraints: const BoxConstraints(minHeight: Space.target),
          padding: const EdgeInsets.symmetric(vertical: Space.s2),
          decoration: BoxDecoration(
            color: picked ? chosenFill(AppColors.accent) : null,
            borderRadius: BorderRadius.circular(Radii.medium),
            border: picked && Shade.dark
                ? Border.fromBorderSide(chosenEdge(AppColors.accent))
                : null,
          ),
          child: Column(
            children: [
              Text(
                weekdayNames[weekdayIndex(day)],
                style: TextStyle(fontSize: TextSize.small, color: ink),
              ),
              const SizedBox(height: Space.s1),
              // A seventh of a narrow phone is less than two digits take
              // with its largest text: they shrink a little, not wrap,
              // and keep a gap from the next day's.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s1),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: TextSize.large,
                      fontWeight: FontWeight.w500,
                      color: ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.s1),
              _dotsOf(dots, picked ? ink : null),
            ],
          ),
        ),
      ),
    );
  }

  /// A dot in its kind's colour for each kind of entry on a day; on the
  /// chosen day all in its words' colour, [solid].
  static Widget _dotsOf(List<Color> dots, Color? solid) => SizedBox(
    height: 6,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final color in dots)
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: solid ?? color,
              shape: BoxShape.circle,
            ),
          ),
      ],
    ),
  );
}

/// A day's records on a line, each as 紀錄 shows it: its mark on the
/// line, its words on its category's tint, its amount. A tap opens it.
class _DayRecords extends StatelessWidget {
  const _DayRecords({
    required this.ledger,
    required this.entries,
    required this.onTap,
    required this.onAdd,
  });

  final Ledger ledger;
  final List<Entry> entries;
  final ValueChanged<Entry> onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s2),
        // The button goes under the words when the text is large.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('這天沒有紀錄', style: mutedText),
            TextButton(
              onPressed: onAdd,
              style: wordButton(AppColors.accent),
              child: const Text('＋ 記一筆'),
            ),
          ],
        ),
      );
    }
    final lastIndex = entries.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in entries.indexed)
          // Each row a node of its own: a merged row only, as a record
          // saved from 記一筆 joined the list under the closing sheet, left
          // the screen reader's tree without a place and threw (Flutter's
          // semantics geometry null; amount_pad_test).
          Semantics(
            key: ValueKey(e.id),
            container: true,
            child: EntryTile(
              ledger: ledger,
              entry: e,
              line: (above: i > 0, below: i < lastIndex),
              onTap: () => onTap(e),
            ),
          ),
      ],
    );
  }
}
