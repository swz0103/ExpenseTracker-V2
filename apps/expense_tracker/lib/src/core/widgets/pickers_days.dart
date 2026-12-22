import 'package:flutter/material.dart';

import 'package:design/month_grid.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'package:core/time/utc_days.dart';
import 'package:core/time/month_arithmetic.dart';

import 'pickers.dart';

/// The calendar of [pickDate], for a page of its own or one opened inside
/// another sheet, the chosen day filled with [color].
class DayChoices extends StatefulWidget {
  const DayChoices({
    super.key,
    required this.selected,
    this.earliest,
    required this.latest,
    required this.onPick,
    this.marked = const {},
    this.marksOf,
    this.today,
    this.color = AppColors.accent,
  });

  final DateTime selected;

  /// The first day that may be chosen; null for any before [latest].
  final DateTime? earliest;
  final DateTime latest;
  final ValueChanged<DateTime> onPick;
  final Set<DateTime> marked;

  /// The days of a month to dot, asked again for each month paged to
  /// (review 50 7); [marked] when not given.
  final Set<DateTime> Function(int year, int month)? marksOf;

  /// Given, 今天, 昨天 and 前天 are cards above the calendar, each with
  /// its date and day of the week.
  final DateTime? today;
  final Color color;

  @override
  State<DayChoices> createState() => _DayChoicesState();
}

class _DayChoicesState extends State<DayChoices> {
  late var _month = DateTime.utc(widget.selected.year, widget.selected.month);

  @override
  Widget build(BuildContext context) {
    final first = _month;
    final marked =
        widget.marksOf?.call(first.year, first.month) ?? widget.marked;
    final latest = widget.latest;
    final atEnd =
        monthIndex(first.year, first.month) >=
        monthIndex(latest.year, latest.month);
    final earliest = widget.earliest;
    final atStart =
        earliest != null &&
        monthIndex(first.year, first.month) <=
            monthIndex(earliest.year, earliest.month);
    // The days written down most: picked at once, without the calendar;
    // one the form does not allow is shown, but cannot be picked.
    final today = widget.today;
    final quick = [
      if (today != null)
        for (final (i, name) in const [
          Words.today,
          Words.yesterday,
          '前天',
        ].indexed)
          (name, today.subtract(Duration(days: i))),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (quick.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s2),
            child: Row(
              children: [
                for (final (i, (name, day)) in quick.indexed) ...[
                  if (i > 0) const SizedBox(width: Space.s2),
                  Expanded(
                    child: _QuickDay(
                      name: name,
                      day: day,
                      picked: day == widget.selected,
                      color: widget.color,
                      onTap: _allowed(day) ? () => widget.onPick(day) : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
        StepSwitch(
          label: formatYMMM(first),
          previousLabel: Words.previousMonth,
          nextLabel: Words.nextMonth,
          iconSize: 20,
          expand: true,
          onPrevious: atStart
              ? null
              : () => setState(() {
                  _month = monthStart(first, -1);
                }),
          onNext: atEnd
              ? null
              : () => setState(() {
                  _month = monthStart(first, 1);
                }),
        ),
        const SizedBox(height: Space.s1),
        MonthGrid(
          year: first.year,
          month: first.month,
          blank: 48,
          day: (d) => _day(DateTime.utc(first.year, first.month, d), marked),
        ),
      ],
    );
  }

  /// Whether [day] may be chosen: from [DayChoices.earliest] to
  /// [DayChoices.latest].
  bool _allowed(DateTime day) {
    final earliest = widget.earliest;
    return !day.isAfter(widget.latest) &&
        (earliest == null || !day.isBefore(earliest));
  }

  Widget _day(DateTime day, Set<DateTime> marked) {
    final future = !_allowed(day);
    final picked = day == widget.selected;
    // Only the chosen day is filled; a day with entries has a dot.
    final ink = picked
        ? solidInk(widget.color)
        : future
        ? AppColors.hint
        : AppColors.ink;
    final dotted = !picked && marked.contains(day);
    // Read out as the whole date, whether it is the one chosen and
    // whether it can be, not as a bare 17.
    return Semantics(
      button: true,
      enabled: !future,
      selected: picked,
      inMutuallyExclusiveGroup: true,
      label: '${formatYMd(day)} ${formatE(day)}',
      // The cell's own tap, which the words left out would take with them.
      onTap: future ? null : () => widget.onPick(day),
      excludeSemantics: true,
      child: _dayCell(
        day,
        picked: picked,
        future: future,
        ink: ink,
        dotted: dotted,
      ),
    );
  }

  Widget _dayCell(
    DateTime day, {
    required bool picked,
    required bool future,
    required Color ink,
    required bool dotted,
  }) {
    return InkResponse(
      onTap: future ? null : () => widget.onPick(day),
      radius: 24,
      child: SizedBox(
        height: 48,
        child: Center(
          // At least 40 across, and taller with the phone's largest text.
          child: Container(
            constraints: const BoxConstraints(
              minWidth: Space.s10,
              minHeight: Space.s10,
            ),
            decoration: BoxDecoration(
              color: picked ? solidFill(widget.color) : null,
              shape: BoxShape.circle,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: TextSize.body,
                    color: ink,
                    fontWeight: picked ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
                if (dotted)
                  Container(
                    key: Keys.dayMark(day),
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.only(top: Space.half),
                    decoration: BoxDecoration(
                      color: deepOf(widget.color),
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 今天, 昨天 or 前天 as a card with its date and day of the week, centred.
class _QuickDay extends StatelessWidget {
  const _QuickDay({
    required this.name,
    required this.day,
    required this.picked,
    required this.color,
    required this.onTap,
  });

  final String name;
  final DateTime day;
  final bool picked;
  final Color color;

  /// Null for a day the form does not allow: its name in the calendar's
  /// grey for such days, and it cannot be picked.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: picked,
      inMutuallyExclusiveGroup: true,
      child: _chip(radius),
    );
  }

  Widget _chip(BorderRadius radius) {
    return TintedChip(
      color: color,
      picked: picked,
      radius: Radii.large,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: Space.s2,
            horizontal: Space.s1,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w700,
                    color: onTap == null
                        ? AppColors.hint
                        : TintedChip.inkOf(color, picked: picked),
                  ),
                ),
                Text(
                  formatMEd(day),
                  style: TextStyle(
                    fontSize: TextSize.caption,
                    color: pickedInk(
                      color,
                      picked: picked,
                      rest: PressColors.quiet,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
