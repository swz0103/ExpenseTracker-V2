import 'package:core/foundation_values.dart'
    show BusinessDate, HolidayCalendar, taiwanHolidays;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:ledger_trade_costs/rules/taiwan_market_days.dart'
    show taiwanMarketDays;

/// The days off the app counts business days with: the tables built in,
/// and the later years this phone downloaded ([learn], `HolidayFeed`). One
/// of each for the whole app, as the clock is (`AppClock`): every screen
/// must give one trade the same settlement day.
abstract final class AppHolidays {
  static var _office = taiwanHolidays;
  static var _market = taiwanMarketDays;

  /// The days banks and offices are closed: when a card payment due on a
  /// day off can be made by.
  static HolidayCalendar get office => _office;

  /// The days the stock exchanges are closed: when a trade settles.
  static HolidayCalendar get market => _market;

  /// Adds the years of [schedule], the exchange's own days off
  /// (`readMarketSchedule`), that the tables built in do not know. Offices
  /// and banks are given the same days: since 2026 the two lists are the
  /// same on every weekday (`taiwan_market_days.dart`).
  static void learn(HolidayCalendar schedule) {
    _office = taiwanHolidays.withYearsOf(schedule);
    _market = taiwanMarketDays.withYearsOf(schedule);
  }

  /// The year whose days off are to be looked for on [today]: this one
  /// when it is unknown, or the next from [askFrom] on; null when neither
  /// is wanted.
  static int? wantedOn(BusinessDate today) => switch (_market.years) {
    final known when !known.contains(today.year) => today.year,
    final known
        when today.month >= askFrom && !known.contains(today.year + 1) =>
      today.year + 1,
    _ => null,
  };

  /// The month from which the next year is looked for: the exchange
  /// announced 2027 in November 2026.
  static const askFrom = 11;

  /// Forgets what was learnt, back to the tables built in.
  @visibleForTesting
  static void reset() {
    _office = taiwanHolidays;
    _market = taiwanMarketDays;
  }
}
