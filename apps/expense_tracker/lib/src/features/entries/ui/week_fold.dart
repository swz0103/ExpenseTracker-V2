import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:design/words/words.dart';

import 'record_lines.dart';

/// A week's line on 紀錄: its days (「10/5 – 10/11」), 本週 for this
/// week, and how many records it holds. A week before this one folds its
/// records under the line; a tap opens it, another folds it again.
class WeekFold extends StatelessWidget {
  const WeekFold(this.week, {super.key, required this.today, this.onTap});

  final WeekLine week;
  final DateTime today;

  /// Opens or folds the week; none for this week, which stays open.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final days = week.from == week.end
        ? formatDay(week.end, today: today)
        : formatDayRange(week.from, week.end, today: today);
    final count = countOf(week.count, CountUnit.entries);
    final folded = week.folded;
    final words = Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  days,
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (week.current) ...[
                const SizedBox(width: Space.s2),
                const Pill(Words.thisWeek, tinted: true),
              ],
              const SizedBox(width: Space.s2),
              Text(count, style: mutedSmall),
            ],
          ),
        ),
        if (onTap != null)
          Transform.rotate(
            angle: folded ? 0 : math.pi / 2,
            child: const GlyphIcon(
              Glyph.next,
              size: 16,
              color: AppColors.muted,
            ),
          ),
      ],
    );
    return Semantics(
      button: onTap != null,
      expanded: onTap == null ? null : !folded,
      onTap: onTap,
      label: '$days${week.current ? '，${Words.thisWeek}' : ''}，$count',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: Space.s3),
        child: Material(
          color: folded ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.large),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.large),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Space.target),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s3),
                child: words,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
