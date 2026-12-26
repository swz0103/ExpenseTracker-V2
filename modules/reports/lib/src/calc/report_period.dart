import 'dart:math';

import 'package:core/foundation_values.dart' show YearMonth;
import 'package:core/time/utc_days.dart';

import 'package:design/display/date.dart';

import '../model/words.dart';

/// How long a report runs.
enum ReportSpan { month, quarter, year, custom }

/// One stretch of a period, as the charts draw it: its label and first
/// and last day.
typedef ReportStretch = (String, DateTime, DateTime);

/// The time a report covers: a month, a quarter, a year, or a run of
/// months the person chose. Two periods over the same months are equal,
/// so the sums worked out for one can be kept for the other.
final class ReportPeriod {
  const ReportPeriod(this.span, this.start, this.end);

  /// The [span] that holds [today]; a chosen range starts as the twelve
  /// months up to it.
  factory ReportPeriod.of(ReportSpan span, DateTime today) =>
      ReportPeriod(span, switch (span) {
        ReportSpan.month => DateTime.utc(today.year, today.month),
        // Back to the first month of its quarter.
        ReportSpan.quarter => monthStart(today, -((today.month - 1) % 3)),
        ReportSpan.year => DateTime.utc(today.year),
        ReportSpan.custom => monthStart(today, -11),
      }, monthStart(today));

  /// The months from [first] to [last], whatever days were picked in them.
  factory ReportPeriod.range(DateTime first, DateTime last) => ReportPeriod(
    ReportSpan.custom,
    DateTime.utc(first.year, first.month),
    DateTime.utc(last.year, last.month),
  );

  final ReportSpan span;

  /// The first month.
  final DateTime start;

  /// The last month of a chosen range. The other spans keep it too, but
  /// their length is fixed, so it plays no part in which months they
  /// cover or in comparing them.
  final DateTime end;

  static DateTime lastDay(DateTime month) =>
      YearMonth.of(month).lastDay.asUtcMidnight;

  int get months => switch (span) {
    ReportSpan.month => 1,
    ReportSpan.quarter => 3,
    ReportSpan.year => 12,
    ReportSpan.custom => YearMonth.of(start).monthsUntil(YearMonth.of(end)) + 1,
  };

  /// The first and last day.
  DateTime get from => start;
  DateTime get to => lastDay(monthStart(start, months - 1));

  /// The first month after the period.
  DateTime get next => monthStart(start, months);

  /// The same length of time just before (a negative [by]) or after.
  ReportPeriod step(int by) => ReportPeriod(
    span,
    monthStart(start, by * months),
    monthStart(end, by * months),
  );

  /// The period in words, 「2026 年 10 月」.
  String get title {
    final beside = this.beside;
    return beside == null ? name : '${formatYear(start.year)} $name';
  }

  /// 「10 月」, 「第 4 季」, 「2026 年」 or 「2026/1 – 2026/10」.
  String get name => switch (span) {
    ReportSpan.month => formatMMM(start.month),
    ReportSpan.quarter => ReportWords.quarterName((start.month - 1) ~/ 3 + 1),
    ReportSpan.year => formatYear(start.year),
    ReportSpan.custom => '${formatYM(start)} – ${formatYM(end)}',
  };

  /// The year [name] leaves out, 「2026」.
  String? get beside => switch (span) {
    ReportSpan.month || ReportSpan.quarter => '${start.year}',
    ReportSpan.year || ReportSpan.custom => null,
  };

  /// The stretches the charts are drawn by: weeks of a month, months of
  /// anything longer.
  List<ReportStretch> get stretches {
    if (span == ReportSpan.month) {
      final last = lastDay(start).day;
      return [
        for (var day = 1; day <= last; day += 7)
          (
            ReportWords.weekFrom(day),
            DateTime.utc(start.year, start.month, day),
            DateTime.utc(start.year, start.month, min(day + 6, last)),
          ),
      ];
    }
    return [
      for (var i = 0; i < months; i++)
        (
          span == ReportSpan.year
              ? '${i + 1}'
              : ReportWords.monthShort(monthStart(start, i).month),
          monthStart(start, i),
          lastDay(monthStart(start, i)),
        ),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod &&
      other.span == span &&
      other.start == start &&
      (span != ReportSpan.custom || other.end == end);

  @override
  int get hashCode =>
      Object.hash(span, start, span == ReportSpan.custom ? end : null);
}
