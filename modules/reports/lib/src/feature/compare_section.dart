import 'dart:math';

import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../model/report_reads.dart';
import 'report_book.dart';

import '../calc/comparison.dart';
import '../calc/report_period.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'package:core/time/utc_days.dart';

import '../model/words.dart';

/// What the period is set against.
enum _Against {
  previous(ReportWords.previous),
  lastYear(ReportWords.lastYear),
  custom(ReportWords.custom);

  const _Against(this.label);

  final String label;
}

/// 比較, on the page itself: the period so far against the same number
/// of days just before it, the same days a year before, or days the
/// person picks. Income, spending and what was left as paired bars, then
/// the categories that moved the most as chips in their colours, each
/// with its change: red for more spent, green for less.
class CompareSection extends StatefulWidget {
  const CompareSection({super.key, required this.book, required this.period});

  final ReportBook book;
  final ReportPeriod period;

  @override
  State<CompareSection> createState() => _CompareSectionState();
}

class _CompareSectionState extends State<CompareSection> {
  var _against = _Against.previous;
  DateTimeRange? _custom;

  DateTime get _today {
    final t = widget.book.view.today;
    return dayOf(t);
  }

  /// The period's days so far.
  (DateTime, DateTime) get _first {
    final period = widget.period;
    final today = _today;
    return (period.from, period.to.isAfter(today) ? today : period.to);
  }

  /// The days set against it, as long as the period has run so far.
  (DateTime, DateTime) get _second {
    final (from, to) = _first;
    final custom = _custom;
    switch (_against) {
      case _Against.previous:
        final before = widget.period.step(-1);
        final end = before.from.add(to.difference(from));
        return (before.from, end.isAfter(before.to) ? before.to : end);
      case _Against.lastYear:
        return (yearBefore(from), yearBefore(to));
      case _Against.custom:
        if (custom == null) return (yearBefore(from), yearBefore(to));
        return (dayOf(custom.start), dayOf(custom.end));
    }
  }

  Future<void> _choose(_Against against) async {
    if (against != _Against.custom) {
      setState(() => _against = against);
      return;
    }
    final book = widget.book;
    final today = _today;
    final first = book.reads.firstDay.isAfter(today)
        ? today
        : book.reads.firstDay;
    final (from, to) = _second;
    final picked = await pickDateRange(
      context,
      first: first,
      last: today,
      initial: from.isBefore(first) || to.isAfter(today)
          ? null
          : DateTimeRange(start: from, end: to),
      title: ReportWords.compareRange,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _against = _Against.custom;
      _custom = picked;
    });
  }

  static String _span((DateTime, DateTime) days) {
    final (from, to) = days;
    return from.year == to.year
        ? '${formatMd(from)}–${formatMd(to)}'
        : '${formatYMd(from)}–${formatYMd(to)}';
  }

  /// The choice of what to set the period against: 上一期, 去年同期 or
  /// 自訂, the custom one reading its [second] days once picked.
  Widget _againstChoices((DateTime, DateTime) second) => Container(
    padding: const EdgeInsets.all(Space.s1),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(Radii.large),
    ),
    child: Row(
      children: [
        for (final against in _Against.values)
          Expanded(
            child: Semantics(
              selected: against == _against,
              button: true,
              child: Material(
                color: against == _against
                    ? AppColors.white
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(Radii.medium),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radii.medium),
                  onTap: () => _choose(against),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: Space.target),
                    child: Center(
                      child: Text(
                        against == _Against.custom && _custom != null
                            ? _span(second)
                            : against.label,
                        style: TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w800,
                          color: against == _against
                              ? AppColors.ink
                              : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final first = _first;
    final second = _second;
    final a = sumsBetween(book.reads, first.$1, first.$2);
    final b = sumsBetween(book.reads, second.$1, second.$2);
    final rows = compare(a, b);
    final largest = [
      a.income,
      b.income,
      a.expense,
      b.expense,
      a.left.abs(),
      b.left.abs(),
    ].fold(1, max);
    final moved = [
      for (final row in rows.skip(3))
        if (row.$2 != row.$3) row,
    ].take(5).toList();
    String then(String label) => _against == _Against.custom
        ? ReportWords.custom
        : label.replaceAll(ReportWords.sameStretch, '');
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _againstChoices(second),
          const SizedBox(height: Space.s2),
          for (final (name, now, before) in rows.take(3))
            _Pair(
              book: book,
              name: name,
              now: now,
              then: before,
              thenLabel: then(_against.label),
              largest: largest,
              color: switch (name) {
                Words.income => AppColors.positive,
                Words.expense => AppColors.negative,
                _ => AppColors.accent,
              },
            ),
          if (moved.isNotEmpty) ...[
            const SizedBox(height: Space.s4),
            const Text(
              ReportWords.mostChanged,
              style: TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: Space.s2),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (name, now, before) in moved)
                  _MovedChip(
                    book: book,
                    category: book.reads.category(name),
                    change: now - before,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 收入, 支出 or 結餘: its name and both amounts on a line, then the
/// period's bar in its colour over the other's, paler.
class _Pair extends StatelessWidget {
  const _Pair({
    required this.book,
    required this.name,
    required this.now,
    required this.then,
    required this.thenLabel,
    required this.largest,
    required this.color,
  });

  final ReportBook book;
  final String name;
  final int now;
  final int then;
  final String thenLabel;
  final int largest;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget bar(int value, Color tone) => ClipRRect(
      borderRadius: BorderRadius.circular(Radii.extraSmall),
      child: SizedBox(
        height: 9,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: (value.abs() / largest).clamp(0.02, 1.0),
            child: ColoredBox(color: tone, child: const SizedBox.expand()),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Space.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: book.money(now),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: ' ／$thenLabel ${book.money(then)}',
                      style: mutedSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s2),
          bar(now, color),
          const SizedBox(height: Space.s1),
          bar(then, tintOf(color, 0.4)),
        ],
      ),
    );
  }
}

/// A category that moved most, as a chip in its colour: its icon, name
/// and the change, red for more spent and green for less.
class _MovedChip extends StatelessWidget {
  const _MovedChip({
    required this.book,
    required this.category,
    required this.change,
  });

  final ReportBook book;
  final ReportCategory category;
  final int change;

  @override
  Widget build(BuildContext context) {
    final color = shownColor(Color(category.color));
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s2,
        Space.s2,
        Space.s3,
        Space.s2,
      ),
      decoration: BoxDecoration(
        color: tintOf(color, 0.22),
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      // The change goes under the name when both do not fit on a line,
      // as a large book's nine digits with large text: beside it the name
      // was broken onto two lines (review 132).
      child: Wrap(
        spacing: Space.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SquareIcon(book.glyphOf(category), color, size: IconTile.inline),
              const SizedBox(width: Space.s2),
              Flexible(
                child: Text(
                  category.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: deepOf(color),
                  ),
                ),
              ),
            ],
          ),
          Text(
            book.orDots(signed(change)),
            semanticsLabel: book.spoken(change),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: change > 0 ? AppColors.negative : AppColors.positive,
            ),
          ),
        ],
      ),
    );
  }
}
