import 'dart:convert';
import 'dart:io';

import 'package:core/foundation_values.dart';
import 'package:ledger_trade_costs/rules/market_schedule.dart';
import 'package:ledger_trade_costs/rules/taiwan_market_days.dart';
import 'package:test/test.dart';

void main() {
  // The exchange's own answers for three years, as downloaded.
  String kept(int year) =>
      File('test/fixtures/holiday_schedule_$year.json').readAsStringSync();

  for (final year in [2025, 2026, 2027]) {
    test('the exchange\'s schedule of $year is the table on record', () {
      final read = readMarketSchedule(kept(year), year)!;
      expect(read.years, {year});
      expect(read.workdays, isEmpty);
      expect(read.holidays.keys.toSet(), {
        for (final day in taiwanMarketDays.holidays.keys)
          if (day.year == year && !day.isWeekend) day,
      });
    });
  }

  test('days that only settle before the Lunar New Year stay open', () {
    final read = readMarketSchedule(kept(2027), 2027)!;
    expect(read.holidays, isNot(contains(BusinessDate(2027, 2, 2))));
    expect(read.holidays, contains(BusinessDate(2027, 2, 4)));
  });

  test('a year not announced yet, or no schedule, is nothing', () {
    expect(
      readMarketSchedule('{"stat":"ok","date":"20280101","data":[]}', 2028),
      isNull,
    );
    for (final body in ['', '<html>', '[]', '{}', '{"data":{}}', '"x"']) {
      expect(readMarketSchedule(body, 2028), isNull, reason: body);
    }
  });

  test('a schedule of another year, cut short or with a strange row is '
      'refused whole', () {
    expect(readMarketSchedule(kept(2027), 2028), isNull);
    final json = jsonDecode(kept(2027)) as Map<String, Object?>;
    final rows = json['data']! as List<Object?>;
    String of(List<Object?> data) => jsonEncode({...json, 'data': data});
    expect(readMarketSchedule(of(rows.sublist(0, 10)), 2027), isNull);
    expect(readMarketSchedule(of([...rows, 'x']), 2027), isNull);
    expect(
      readMarketSchedule(
        of([
          ...rows,
          ['12/31', '補假', ''],
        ]),
        2027,
      ),
      isNull,
    );
    expect(
      readMarketSchedule(
        of([
          for (var day = 1; day <= 28; day++)
            for (final month in ['06', '07', '08'])
              ['2027-$month-${'$day'.padLeft(2, '0')}', '放假', ''],
        ]),
        2027,
      ),
      isNull,
      reason: 'more days off than a year has',
    );
    expect(readMarketSchedule(of(rows), 2027), isNotNull);
  });
}
