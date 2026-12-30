import 'package:flutter/material.dart';

import 'package:core/time/month_arithmetic.dart';

import 'components/cards.dart';
import 'components/colours.dart';
import 'components/one_line.dart';
import 'controls.dart';
import 'display/date.dart';
import 'feedback.dart';
import 'shape.dart';
import 'spacing.dart';
import 'theme.dart';

/// A sheet of months to pick one from: the years from [earliest]'s, or
/// [firstYear], to [latest]'s, or two after [now]'s, twelve months each.
Future<(int, int)?> pickMonth(
  BuildContext context, {
  required (int, int) chosen,
  required (int, int) now,
  (int, int)? earliest,
  (int, int)? latest,
  int? firstYear,
}) => _pick(
  context,
  (pick) => MonthChoices(
    chosen: chosen,
    firstYear: earliest?.$1 ?? firstYear ?? now.$1,
    lastYear: latest?.$1 ?? now.$1 + 2,
    earliest: earliest,
    latest: latest,
    onPick: pick,
  ),
);

/// A sheet of a year's [parts], [columns] to a row, such as its quarters
/// or its draws: each by its name, with what picking it gives, and whether
/// it may be picked.
Future<T?> pickPart<T extends Object>(
  BuildContext context, {
  required T chosen,
  required int year,
  required int firstYear,
  required int lastYear,
  required int columns,
  required List<(String, T, bool)> Function(int year) parts,
}) => _pick(
  context,
  (pick) => PeriodChoices(
    year: year,
    firstYear: firstYear,
    lastYear: lastYear,
    columns: columns,
    cards: (year) => [
      for (final (name, part, allowed) in parts(year))
        PeriodCard(
          name,
          chosen: part == chosen,
          onTap: allowed ? () => pick(part) : null,
        ),
    ],
  ),
);

/// A sheet of the years from [first] to [last], the latest first.
Future<int?> pickYear(
  BuildContext context, {
  required int chosen,
  required int first,
  required int last,
}) => _pick(
  context,
  (pick) => CardGrid(columns: 3, gap: 8, [
    for (var year = last; year >= first; year--)
      PeriodCard(
        formatYear(year),
        chosen: year == chosen,
        onTap: () => pick(year),
      ),
  ]),
);

Future<T?> _pick<T extends Object>(
  BuildContext context,
  Widget Function(ValueChanged<T> pick) choices,
) => showSheet<T>(
  context,
  (context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
    child: choices(Navigator.of(context).pop),
  ),
);

/// The twelve months of a year as cards to pick one from, with the years
/// in a row over them ([YearRow]): in a sheet of its own (`pickMonth`), or
/// in place of a calendar's days.
class MonthChoices extends StatelessWidget {
  const MonthChoices({
    super.key,
    required this.chosen,
    required this.firstYear,
    required this.lastYear,
    this.earliest,
    this.latest,
    required this.onPick,
  });

  final (int, int) chosen;
  final int firstYear;
  final int lastYear;

  /// The first and the last month that may be chosen.
  final (int, int)? earliest;
  final (int, int)? latest;
  final ValueChanged<(int, int)> onPick;

  bool _allowed(int year, int month) {
    final at = monthIndex(year, month);
    final first = earliest;
    final last = latest;
    return (first == null || at >= monthIndex(first.$1, first.$2)) &&
        (last == null || at <= monthIndex(last.$1, last.$2));
  }

  @override
  Widget build(BuildContext context) => PeriodChoices(
    year: chosen.$1,
    firstYear: firstYear,
    lastYear: lastYear,
    columns: 4,
    cards: (year) => [
      for (var m = 1; m <= DateTime.monthsPerYear; m++)
        PeriodCard(
          formatMMM(m),
          chosen: chosen == (year, m),
          onTap: _allowed(year, m) ? () => onPick((year, m)) : null,
        ),
    ],
  );
}

/// The parts of a year, such as its months, quarters or draws, as cards
/// ([PeriodCard]) under a row of the years.
class PeriodChoices extends StatefulWidget {
  const PeriodChoices({
    super.key,
    required this.year,
    required this.firstYear,
    required this.lastYear,
    required this.columns,
    required this.cards,
  });

  /// The year shown at first.
  final int year;
  final int firstYear;
  final int lastYear;
  final int columns;

  /// The cards of a year.
  final List<Widget> Function(int year) cards;

  @override
  State<PeriodChoices> createState() => _PeriodChoicesState();
}

class _PeriodChoicesState extends State<PeriodChoices> {
  late var _year = widget.year;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      YearRow(
        year: _year,
        first: widget.firstYear,
        last: widget.lastYear,
        onChanged: (year) => setState(() => _year = year),
      ),
      const SizedBox(height: Space.s2),
      CardGrid(columns: widget.columns, gap: 8, widget.cards(_year)),
    ],
  );
}

/// The years from [first] to [last] in a row to pick one from, scrolled to
/// [year]; a year alone is only named. [year] is there whatever the two
/// ends are.
class YearRow extends StatefulWidget {
  const YearRow({
    super.key,
    required this.year,
    required this.first,
    required this.last,
    required this.onChanged,
  });

  final int year;
  final int first;
  final int last;
  final ValueChanged<int> onChanged;

  @override
  State<YearRow> createState() => _YearRowState();
}

class _YearRowState extends State<YearRow> {
  final _shown = GlobalKey();

  @override
  void initState() {
    super.initState();
    // The row starts at its first year, which may be years before.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _shown.currentContext;
      if (at != null) Scrollable.ensureVisible(at, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final year = widget.year;
    final first = year < widget.first ? year : widget.first;
    final last = year > widget.last ? year : widget.last;
    if (first == last) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.target),
        child: Center(
          heightFactor: 1,
          child: Text(
            formatYear(year),
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var y = first; y <= last; y++)
            Padding(
              key: y == year ? _shown : null,
              padding: EdgeInsetsDirectional.only(
                start: y == first ? 0 : Space.s2,
              ),
              child: ChoicePill(
                label: formatYear(y),
                selected: y == year,
                onTap: () => widget.onChanged(y),
              ),
            ),
        ],
      ),
    );
  }
}

/// A month, a quarter or a draw to pick, one solid block when [chosen]; one
/// that may not be picked ([onTap] null) is quiet, thin and not raised as a
/// button is. [under] says something
/// of it, such as how much of its budget went, in [underTone].
class PeriodCard extends StatelessWidget {
  const PeriodCard(
    this.label, {
    super.key,
    this.under,
    this.underTone = AppColors.muted,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final String? under;
  final Color underTone;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final under = this.under;
    final ink = chosen
        ? solidInk(AppColors.accent)
        : onTap == null
        ? AppColors.hint
        : AppColors.ink;
    return ReadAsButton(
      selected: chosen,
      enabled: onTap != null,
      label: label,
      value: under?.trim(),
      onTap: onTap,
      child: Material(
        color: chosen
            ? solidFill(AppColors.accent)
            : onTap == null
            ? AppColors.track
            : PressColors.choice,
        borderRadius: BorderRadius.circular(Radii.large),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Space.target),
            child: Padding(
              padding: const EdgeInsets.all(Space.s1),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OneLine(
                    label,
                    alignment: Alignment.center,
                    style: TextStyle(
                      fontSize: TextSize.title,
                      fontWeight: onTap == null
                          ? FontWeight.w500
                          : FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  if (under != null)
                    OneLine(
                      under,
                      alignment: Alignment.center,
                      style: TextStyle(
                        fontSize: TextSize.small,
                        fontWeight: FontWeight.w700,
                        color: chosen ? ink : pressInk(underTone),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
