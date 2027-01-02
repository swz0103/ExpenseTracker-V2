import 'package:core/foundation_values.dart'
    show BusinessDate, HolidayCalendar, YearMonth;

/// Two months whose invoices are drawn together, such as September and
/// October: drawn on the 25th of the month after, paid out from the 6th
/// of the month after that for three months, and on to the next working
/// day when the last is a day off (統一發票給獎辦法).
final class DrawPeriod implements Comparable<DrawPeriod> {
  /// The period [month] is in: January and February, March and April, and
  /// so on.
  DrawPeriod(YearMonth month)
    : first = month.month.isOdd ? month : month.previous;

  /// The period an invoice dated [day] is drawn in.
  factory DrawPeriod.of(DateTime day) => DrawPeriod(YearMonth.of(day));

  /// The latest period drawn by [today]: its numbers are out from the
  /// afternoon of the day itself.
  factory DrawPeriod.latestDrawn(DateTime today) {
    var period = DrawPeriod.of(today);
    while (period.drawnOn.isAfter(today)) {
      period = period.previous;
    }
    return period;
  }

  /// The period [text] names, as [toString] writes one (`2026-09`); null
  /// when it names none.
  static DrawPeriod? tryParse(String text) {
    final month = _written.firstMatch(text);
    if (month == null) return null;
    final [year, number] = [
      for (final part in month.groups(const [1, 2])) int.parse(part!),
    ];
    return DrawPeriod(YearMonth(year, number));
  }

  static final _written = RegExp(r'^(?!0000)(\d{4})-(0[1-9]|1[0-2])$');

  /// Its first month, an odd one.
  final YearMonth first;

  /// Its second month.
  YearMonth get second => first.next;

  DrawPeriod get next => DrawPeriod(first.addMonths(2));
  DrawPeriod get previous => DrawPeriod(first.addMonths(-2));

  /// The day its numbers are drawn.
  DateTime get drawnOn => _dayOf(2, 25);

  /// The first day a prize is paid out.
  DateTime get claimFrom => _dayOf(3, 6);

  /// The last day a prize is paid out: the next working day by [calendar]
  /// when the 5th it falls on is a day off.
  DateTime claimUntil(HolidayCalendar calendar) =>
      calendar.onOrAfter(BusinessDate.of(_dayOf(6, 5))).value.asUtcMidnight;

  DateTime _dayOf(int monthsLater, int day) =>
      first.addMonths(monthsLater).asUtcMidnight.add(Duration(days: day - 1));

  bool isDrawnBy(DateTime today) => !drawnOn.isAfter(today);

  /// How many days from [today] a prize can still be claimed, the last
  /// day ([claimUntil]) itself counted as 0; null once it is over.
  int? claimDaysLeft(DateTime today, HolidayCalendar calendar) {
    final left = claimUntil(calendar).difference(today).inDays;
    return left < 0 ? null : left;
  }

  @override
  int compareTo(DrawPeriod other) => first.compareTo(other.first);

  @override
  bool operator ==(Object other) => other is DrawPeriod && other.first == first;

  @override
  int get hashCode => first.hashCode;

  /// Its first month as `YYYY-MM`, what its numbers are kept under.
  @override
  String toString() => '$first';
}
