import 'package:core/foundation_values.dart';
import 'package:market/market_data.dart';
import 'package:test/test.dart';

void main() {
  /// Closed on Friday 2026-12-25 and on 2027-01-01, as a table has them.
  final calendar = HolidayCalendar.parse('''
years:2026,2027
2026-12-25,holiday,行憲紀念日
2027-01-01,holiday,元旦
''');

  BusinessDate at(DateTime taipei, [HolidayCalendar? days]) =>
      lastSession(taipei.subtract(const Duration(hours: 8)), days ?? calendar);

  test('the last session is the day before until 14:30 in Taipei, then the '
      'day itself', () {
    // Tuesday 2026-12-15.
    expect(at(DateTime.utc(2026, 12, 15, 0, 0)), BusinessDate(2026, 12, 14));
    expect(at(DateTime.utc(2026, 12, 15, 14, 29)), BusinessDate(2026, 12, 14));
    expect(at(DateTime.utc(2026, 12, 15, 14, 30)), BusinessDate(2026, 12, 15));
    expect(at(DateTime.utc(2026, 12, 16, 5, 0)), BusinessDate(2026, 12, 15));
  });

  test('a weekend, a day off and both together are passed over', () {
    // Saturday and Sunday: Friday's. Monday morning too.
    expect(at(DateTime.utc(2026, 12, 19, 20)), BusinessDate(2026, 12, 18));
    expect(at(DateTime.utc(2026, 12, 20, 20)), BusinessDate(2026, 12, 18));
    expect(at(DateTime.utc(2026, 12, 21, 9)), BusinessDate(2026, 12, 18));
    // Friday the 25th is off, and the weekend after it: Thursday's.
    expect(at(DateTime.utc(2026, 12, 27, 20)), BusinessDate(2026, 12, 24));
    // Over the year's end.
    expect(at(DateTime.utc(2027, 1, 1, 20)), BusinessDate(2026, 12, 31));
  });

  test('a year the table does not know has its weekends only', () {
    final none = HolidayCalendar(
      years: const {},
      holidays: const {},
      workdays: const {},
    );
    expect(
      at(DateTime.utc(2026, 12, 25, 20), none),
      BusinessDate(2026, 12, 25),
    );
    expect(
      at(DateTime.utc(2026, 12, 26, 20), none),
      BusinessDate(2026, 12, 25),
    );
  });

  test('a day list is of the day its first row says', () {
    expect(
      dayOfList('[\n{"Date":"1151231","Code":"00400A","Name":"主動'),
      BusinessDate(2026, 12, 31),
    );
    expect(dayOfList('[{"Date": "1160104"}]'), BusinessDate(2027, 1, 4));
    for (final none in ['', '[]', '<html>', '{"Date":"2026"}']) {
      expect(dayOfList(none), isNull, reason: none);
    }
    // Seven digits that are no date.
    expect(dayOfList('[{"Date":"1151331"}]'), isNull);
  });

  test('a day is written as the lists write it', () {
    expect(rocText(BusinessDate(2026, 12, 31)), '1151231');
    expect(rocText(BusinessDate(2027, 1, 4)), '1160104');
    expect(rocDate('1160104'), BusinessDate(2027, 1, 4));
  });
}
