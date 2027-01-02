import 'package:core/foundation_values.dart'
    show BusinessDate, HolidayCalendar, YearMonth, taiwanHolidays;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/calc/draw_period.dart';

DateTime day(int year, int month, int day) => DateTime.utc(year, month, day);

void main() {
  final autumn = DrawPeriod(YearMonth(2026, 9));

  test('two months are one period, whichever of them it is made from', () {
    expect(DrawPeriod(YearMonth(2026, 10)), autumn);
    expect(DrawPeriod(YearMonth(2026, 10)).hashCode, autumn.hashCode);
    expect(DrawPeriod.of(day(2026, 9, 1)), autumn);
    expect(DrawPeriod.of(day(2026, 10, 31)), autumn);
    expect(DrawPeriod.of(day(2026, 11, 1)), isNot(autumn));
    expect((autumn.first.month, autumn.second.month), (9, 10));
    expect('$autumn', '2026-09');
  });

  test('the periods follow on across the year', () {
    final winter = autumn.next;
    expect('$winter', '2026-11');
    expect('${winter.next}', '2027-01');
    expect(winter.next.previous, winter);
    expect(autumn.compareTo(winter), isNegative);
    expect(winter.compareTo(autumn), isPositive);
  });

  test('drawn on the 25th after, paid from the 6th of the month after that '
      'for three months, as the ministry says of each', () {
    expect(autumn.drawnOn, day(2026, 11, 25));
    expect(autumn.claimFrom, day(2026, 12, 6));
    expect(autumn.claimUntil(taiwanHolidays), day(2027, 3, 5));
    final summer = DrawPeriod(YearMonth(2026, 7));
    expect(summer.drawnOn, day(2026, 9, 25));
    expect(summer.claimFrom, day(2026, 10, 6));
    expect(summer.claimUntil(taiwanHolidays), day(2027, 1, 5));
  });

  test('the latest drawn turns over on the day of the draw', () {
    expect(DrawPeriod.latestDrawn(day(2026, 11, 24)), autumn.previous);
    expect(DrawPeriod.latestDrawn(day(2026, 11, 25)), autumn);
    expect(DrawPeriod.latestDrawn(day(2027, 1, 24)), autumn);
    expect(DrawPeriod.latestDrawn(day(2027, 1, 25)), autumn.next);
    expect(autumn.isDrawnBy(day(2026, 11, 24)), isFalse);
    expect(autumn.isDrawnBy(day(2026, 11, 25)), isTrue);
  });

  test('a last day that is a day off moves on to the next working day, as '
      'the ministry gives it for each period', () {
    DateTime until(int year, int month) =>
        DrawPeriod(YearMonth(year, month)).claimUntil(taiwanHolidays);
    expect(until(2025, 11), day(2026, 5, 5));
    // The 5th a Sunday, then a Saturday.
    expect(until(2026, 1), day(2026, 7, 6));
    expect(until(2026, 3), day(2026, 9, 7));
    expect(until(2026, 5), day(2026, 11, 5));
    // The first day stays the 6th, a day off or not.
    expect(DrawPeriod(YearMonth(2026, 7)).claimFrom, day(2026, 10, 6));
    expect(DrawPeriod(YearMonth(2026, 9)).claimFrom, day(2026, 12, 6));
  });

  test('a holiday learnt later moves it as well', () {
    // 5 March 2027, a Friday, were it a day off.
    final learnt = HolidayCalendar(
      years: const {2027},
      holidays: {BusinessDate(2027, 3, 5): '補假'},
      workdays: const {},
    );
    expect(autumn.claimUntil(learnt), day(2027, 3, 8));
    expect(autumn.claimDaysLeft(day(2027, 3, 8), learnt), 0);
    expect(autumn.claimDaysLeft(day(2027, 3, 9), learnt), isNull);
  });

  test('the days left to claim, its last day being none', () {
    int? left(DateTime today) => autumn.claimDaysLeft(today, taiwanHolidays);
    expect(left(day(2026, 12, 22)), 73);
    expect(left(day(2027, 3, 5)), 0);
    expect(left(day(2027, 3, 6)), isNull);
  });

  test('a period reads back what it writes, and nothing else', () {
    expect(DrawPeriod.tryParse('$autumn'), autumn);
    expect(DrawPeriod.tryParse('2026-10'), autumn);
    for (final none in [
      '2026-13',
      '2026-00',
      '0000-01',
      '2026-9',
      'soon',
      '',
    ]) {
      expect(DrawPeriod.tryParse(none), isNull, reason: none);
    }
  });
}
