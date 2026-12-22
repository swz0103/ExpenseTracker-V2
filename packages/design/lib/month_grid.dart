import 'package:flutter/material.dart';

import 'spacing.dart';
import 'theme.dart';
import 'display/date.dart';

import 'package:core/time/utc_days.dart';

/// A month as the app's calendars draw it: the days of the week across,
/// from Sunday, then a row a week. Every calendar of the app is one, so
/// they read alike: the days of the months before and after are left
/// blank, and [day] draws only the month's own, numbered from 1.
///
/// Six rows whatever the month, so a panel's height does not jump from
/// month to month.
class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.year,
    required this.month,
    required this.day,
    this.blank = 0,
  });

  final int year;

  /// From 1, as [DateTime] counts them.
  final int month;
  final Widget Function(int day) day;

  /// How tall a blank day is: as tall as a day, where a whole week may be
  /// blank (the sixth row of a short month).
  final double blank;

  @override
  Widget build(BuildContext context) {
    final lead = weekdayIndex(DateTime.utc(year, month));
    final days = monthEnd(year, month).day;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final name in weekdayNames)
              Expanded(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: weekdayWords,
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.s1),
        for (var week = 0; week < 6; week++)
          Row(
            children: [
              for (var d = 0; d < 7; d++)
                Expanded(
                  child: switch (week * 7 + d - lead + 1) {
                    final n when n >= 1 && n <= days => day(n),
                    _ => SizedBox(height: blank),
                  },
                ),
            ],
          ),
      ],
    );
  }
}

/// The days of the week over a month: muted, and heavy enough that the
/// thin strokes of 二, 三 and 四 draw solid at this size and read at 4.5:1
/// (review 65 #6).
const weekdayWords = TextStyle(
  fontSize: TextSize.small,
  fontWeight: FontWeight.w700,
  color: AppColors.hint,
);
