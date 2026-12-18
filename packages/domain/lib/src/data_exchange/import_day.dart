import 'package:core/foundation_values.dart'
    show BusinessDate, daysInMonth, maxYear, rocYearOffset;

/// The earliest year a date read from an imported file may be in
/// (decision D93): an earlier one is a year misread, such as a
/// Republic of China year taken for a Gregorian one, never a record.
const earliestImportYear = 1950;

/// Why a text is not a day of an imported file.
enum DayProblem {
  /// Not a date at all, or not one of the calendar (Feb 30).
  unreadable,

  /// A year of one or two digits (`26/10/01`): it could be 2026 or the
  /// Republic of China's 26 (1937), so it is not guessed at (D93).
  shortYear,

  /// Before [earliestImportYear] (D93).
  tooEarly,

  /// After the last day an entry may be dated (`latest` of
  /// [readImportDay]): a year misread, such as ROC 999 for 2910 (r13 F6).
  tooLate,
}

/// A day read from an imported file, or why it could not be.
sealed class ImportDay {
  const ImportDay();
}

final class DayRead extends ImportDay {
  const DayRead(this.date);

  final BusinessDate date;
}

final class DayRefused extends ImportDay {
  const DayRefused(this.problem);

  final DayProblem problem;
}

/// The day [text] writes, by decision D93: a year of four digits is
/// Gregorian (2026-03-05, 2026/3/5, 2026.3.5, 20260305), one of three is
/// the Republic of China's (115/3/5, 1150305), 年月日 written out
/// (2026年3月5日, 115年3月5日), a time of day after it read past
/// (`2026/03/05 14:22`, review 53 6 and 66 6), one of one or two is
/// refused as [DayProblem.shortYear], a day before
/// [earliestImportYear] as [DayProblem.tooEarly], and one after [latest],
/// the last day an entry written today may be dated, as
/// [DayProblem.tooLate].
///
/// A time with a zone or offset (`2026-03-05T16:30:00Z`,
/// `…T14:22+09:00`) is a moment, not a day: it is on the day it is where
/// the book is kept, [local] of it (the device's own time by default),
/// so a purchase at 00:30 in Taipei written in UTC is not put on the day
/// before.
ImportDay readImportDay(
  String text, {
  BusinessDate? latest,
  DateTime Function(DateTime moment)? local,
}) {
  var value = text.trim();
  ({int hour, int minute, int second, String zone})? time;
  if (_time.firstMatch(value) case final t?) {
    // A time that is no time of day (25:99) is not read past (review 66
    // 6).
    final (h, m, sec) = (int.parse(t[1]!), int.parse(t[2]!), t[3]);
    if (h > 23 || m > 59 || (sec != null && int.parse(sec) > 59)) {
      return const DayRefused(DayProblem.unreadable);
    }
    if (t[4] case final zone?) {
      time = (
        hour: h,
        minute: m,
        second: sec == null ? 0 : int.parse(sec),
        zone: zone,
      );
    }
    value = value.substring(0, t.start);
  }
  final String year;
  final String month;
  final String day;
  final compact = _compact.firstMatch(value);
  if (compact != null) {
    (year, month, day) = (compact[1]!, compact[2]!, compact[3]!);
  } else {
    final parts = _separated.firstMatch(value);
    if (parts == null) return const DayRefused(DayProblem.unreadable);
    (year, month, day) = (parts[1]!, parts[2]!, parts[3]!);
  }
  if (year.length < 3) return const DayRefused(DayProblem.shortYear);
  final written = int.parse(year);
  final gregorian = year.length == 3 ? written + rocYearOffset : written;
  final m = int.parse(month);
  final d = int.parse(day);
  if (m < 1 || m > 12 || d < 1 || d > daysInMonth(gregorian, m)) {
    return const DayRefused(DayProblem.unreadable);
  }
  if (gregorian < earliestImportYear) {
    return const DayRefused(DayProblem.tooEarly);
  }
  var date = BusinessDate(gregorian, m, d);
  if (time != null) {
    final moment = DateTime.utc(
      gregorian,
      m,
      d,
      time.hour,
      time.minute,
      time.second,
    ).subtract(_offsetOf(time.zone));
    final there = (local ?? _deviceLocal)(moment);
    if (there.year > maxYear) return const DayRefused(DayProblem.tooLate);
    date = BusinessDate(there.year, there.month, there.day);
  }
  if (date.year < earliestImportYear) {
    return const DayRefused(DayProblem.tooEarly);
  }
  if (latest != null && date.compareTo(latest) > 0) {
    return const DayRefused(DayProblem.tooLate);
  }
  return DayRead(date);
}

DateTime _deviceLocal(DateTime moment) => moment.toLocal();

/// How far ahead of UTC a zone written `Z`, `+08:00` or `-0500` is.
Duration _offsetOf(String zone) {
  if (zone == 'Z') return Duration.zero;
  final digits = zone.substring(1).replaceAll(':', '');
  final offset = Duration(
    hours: int.parse(digits.substring(0, 2)),
    minutes: int.parse(digits.substring(2)),
  );
  return zone.startsWith('-') ? -offset : offset;
}

/// 20260305, 1150305 and 261005: the year, then two digits each of the
/// month and the day.
final _compact = RegExp(r'^(\d{2,4})(\d{2})(\d{2})$');

/// 2026-03-05, 2026/3/5, 115.3.5, 26/10/01, 2026年3月5日.
final _separated = RegExp(
  r'^(\d{1,4})(?:[-/.]|年)(\d{1,2})(?:[-/.]|月)(\d{1,2})日?$',
);

/// A time of day after the date: ` 14:22`, ` 14:22:01` or `T14:22`,
/// with milliseconds and a zone (`Z`) or offset (`+08:00`) after it, as
/// ISO 8601 writes them: `T14:22:01.250+08:00`.
final _time = RegExp(
  r'(?:\s+|T)(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?'
  r'(?:\s*(Z|[+-]\d{2}:?\d{2}))?$',
);
