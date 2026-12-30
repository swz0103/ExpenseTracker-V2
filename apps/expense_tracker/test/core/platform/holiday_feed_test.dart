import 'package:core/foundation_values.dart';
import 'package:core/time/clock.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart' show payByOf;
import 'package:expense_tracker/src/core/ledger/trading.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/core/ledger/app_holidays.dart';
import 'package:expense_tracker/src/core/platform/holiday_feed.dart';
import 'package:expense_tracker/src/core/platform/holidays_kept.dart';
import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:flutter_test/flutter_test.dart';

/// The exchange, made up: [answer] for any year, or [error] thrown.
final class _Exchange implements HolidayPort {
  HolidayCalendar? answer;
  Exception? error;
  final asked = <int>[];

  @override
  Future<HolidayCalendar?> daysOff(int year) async {
    asked.add(year);
    if (error case final error?) throw error;
    return answer;
  }
}

/// 2028 with its first business Monday and Tuesday off.
final _of2028 = HolidayCalendar(
  years: {2028},
  holidays: {BusinessDate(2028, 1, 6): '休市', BusinessDate(2028, 1, 7): '休市'},
  workdays: const {},
);

void main() {
  void on(int year, int month, int day) =>
      AppClock.use(FixedClock(UtcInstant(DateTime.utc(year, month, day, 4))));

  setUp(AppHolidays.reset);
  tearDown(() {
    AppHolidays.reset();
    AppClock.reset();
    ErrorLog.instance.clear();
  });

  final trade = DateTime.utc(2028, 1, 5);

  test('the next year is looked for from November, this one whenever it is '
      'missing', () {
    int? wanted(int y, int m, int d) =>
        AppHolidays.wantedOn(BusinessDate(y, m, d));
    expect(wanted(2027, 10, 31), isNull);
    expect(wanted(2027, 11, 1), 2028);
    expect(wanted(2028, 1, 1), 2028);
    AppHolidays.learn(_of2028);
    expect(wanted(2027, 12, 31), isNull);
    expect(wanted(2028, 10, 31), isNull);
    expect(wanted(2028, 11, 1), 2029);
  });

  test('a year downloaded moves the settlement and the payment day past '
      'its days off', () async {
    on(2028, 1, 5);
    expect(settlementDay(trade), isA<WeekendsOnly<BusinessDate>>());
    expect(settlementDay(trade).value, BusinessDate(2028, 1, 7));
    final exchange = _Exchange()..answer = _of2028;
    final feed = HolidayFeed(HolidaysKept(), port: exchange);
    await feed.refresh();
    expect(exchange.asked, [2028]);
    final settles = settlementDay(trade);
    expect(settles, isA<Verified<BusinessDate>>());
    expect(settles.value, BusinessDate(2028, 1, 11));
    expect(payByOf(DateTime.utc(2028, 1, 6)).value, BusinessDate(2028, 1, 10));
    // Known now: it is not asked for again.
    await feed.refresh(force: true);
    expect(exchange.asked, [2028]);
  });

  test('the years built in are never replaced by what is downloaded', () {
    AppHolidays.learn(
      HolidayCalendar(
        years: {2026},
        holidays: {BusinessDate(2026, 10, 7): '別的'},
        workdays: const {},
      ),
    );
    expect(
      settlementDay(DateTime.utc(2026, 10, 6)).value,
      BusinessDate(2026, 10, 8),
    );
  });

  test('a year not announced yet is asked for once a day', () async {
    on(2027, 11, 1);
    final exchange = _Exchange();
    final kept = HolidaysKept();
    await HolidayFeed(kept, port: exchange).refresh();
    await HolidayFeed(kept, port: exchange).refresh();
    expect(exchange.asked, [2028]);
    on(2027, 11, 2);
    exchange.answer = _of2028;
    await HolidayFeed(kept, port: exchange).refresh();
    expect(exchange.asked, [2028, 2028]);
    expect(kept.days.years, {2028});
  });

  test('no connection changes nothing and is tried again', () async {
    on(2027, 12, 1);
    final exchange = _Exchange()..error = Exception('offline');
    final kept = HolidaysKept();
    final feed = HolidayFeed(kept, port: exchange);
    await feed.refresh();
    expect(feed.problem, isNotNull);
    expect(kept.tried, isNull);
    await feed.refresh();
    expect(exchange.asked, [2028, 2028]);
  });

  test(
    'nothing is asked for before it is wanted, nor without a port',
    () async {
      on(2027, 6, 1);
      final exchange = _Exchange();
      await HolidayFeed(HolidaysKept(), port: exchange).refresh(force: true);
      expect(exchange.asked, isEmpty);
      on(2028, 6, 1);
      await HolidayFeed(HolidaysKept()).refresh();
    },
  );

  test('what was downloaded is read back and given to the app at the next '
      'start', () async {
    on(2028, 1, 5);
    final kept = HolidaysKept()..keep(BusinessDate(2027, 11, 20), _of2028);
    final again = HolidaysKept()..readPlain(JsonFields(kept.plainFields));
    expect(again.tried, BusinessDate(2027, 11, 20));
    expect(again.days.years, {2028});
    expect(again.days.holidays, _of2028.holidays);
    await HolidayFeed(again).refresh();
    expect(settlementDay(trade).value, BusinessDate(2028, 1, 11));
  });

  test('a year kept with a day that cannot be read is left out whole', () {
    final kept = HolidaysKept()
      ..readPlain(
        JsonFields({
          'marketDaysOff': {
            '2028': {'2028-01-06': '休市', 'x': '休市'},
            '2029': {'2029-01-01': '開國紀念日'},
            '2030': {'2031-01-01': '別年'},
            '2032': <String, Object?>{},
            'x': {'2033-01-03': '休市'},
          },
        }),
      );
    expect(kept.days.years, {2029});
  });
}
