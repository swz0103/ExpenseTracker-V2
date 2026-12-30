import 'package:core/foundation_values.dart' show HolidayCalendar;
import 'package:ledger_trade_costs/rules/market_schedule.dart';
import 'package:market/market_data.dart';

import '../../core/platform/holiday_feed.dart';

/// [HolidayPort] on the phone: the stock exchange's 市場開休市日期 of a year,
/// one small file, the same for everyone.
final class ExchangeHolidayPort implements HolidayPort {
  const ExchangeHolidayPort(this._transport);

  final MarketTransport _transport;

  /// The exchange's schedule of [year].
  static Uri uriOf(int year) => Uri.https(
    MarketDataGateway.twseHistoryHost,
    '/rwd/zh/holidaySchedule/holidaySchedule',
    {'date': '${year}0101', 'response': 'json'},
  );

  @override
  Future<HolidayCalendar?> daysOff(int year) async {
    final response = await _transport.get(uriOf(year));
    if (response.statusCode != 200) {
      // Exception to error data: a number the server gave.
      throw StateError('The schedule was refused: ${response.statusCode}');
    }
    return readMarketSchedule(response.body, year);
  }
}
