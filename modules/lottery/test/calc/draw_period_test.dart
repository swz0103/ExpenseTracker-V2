import 'package:core/foundation_values.dart' show YearMonth;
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
    expect(autumn.claimUntil, day(2027, 3, 5));
    final summer = DrawPeriod(YearMonth(2026, 7));
    expect(summer.drawnOn, day(2026, 9, 25));
    expect(summer.claimFrom, day(2026, 10, 6));
    expect(summer.claimUntil, day(2027, 1, 5));
  });

  test('the latest drawn turns over on the day of the draw', () {
    expect(DrawPeriod.latestDrawn(day(2026, 11, 24)), autumn.previous);
    expect(DrawPeriod.latestDrawn(day(2026, 11, 25)), autumn);
    expect(DrawPeriod.latestDrawn(day(2027, 1, 24)), autumn);
    expect(DrawPeriod.latestDrawn(day(2027, 1, 25)), autumn.next);
    expect(autumn.isDrawnBy(day(2026, 11, 24)), isFalse);
    expect(autumn.isDrawnBy(day(2026, 11, 25)), isTrue);
  });

  test('the days left to claim, its last day being none', () {
    expect(autumn.claimDaysLeft(day(2026, 12, 22)), 73);
    expect(autumn.claimDaysLeft(day(2027, 3, 5)), 0);
    expect(autumn.claimDaysLeft(day(2027, 3, 6)), isNull);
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
