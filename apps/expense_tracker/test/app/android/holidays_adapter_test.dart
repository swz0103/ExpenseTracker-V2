import 'dart:io';

import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/app/android/holidays_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_adapters.dart';
import 'package:market/market_data.dart';

final class _Exchange implements MarketTransport {
  _Exchange(this.answer);

  final MarketResponse answer;
  final asked = <Uri>[];

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked.add(uri);
    return answer;
  }
}

void main() {
  final schedule = File(
    '../../packages/ledger/trade_costs/test/fixtures/holiday_schedule_2027.json',
  ).readAsStringSync();

  test('asks the exchange for the year and reads its days off', () async {
    final exchange = _Exchange(MarketResponse(200, schedule));
    final read = await ExchangeHolidayPort(exchange).daysOff(2027);
    expect(
      '${exchange.asked.single}',
      'https://www.twse.com.tw/rwd/zh/holidaySchedule/holidaySchedule'
          '?date=20270101&response=json',
    );
    expect(IoMarketTransport.hosts, contains(exchange.asked.single.host));
    expect(read!.years, {2027});
    expect(read.holidays, contains(BusinessDate(2027, 2, 4)));
  });

  test('a refusal is a failure, not a year without days off', () {
    final exchange = _Exchange(MarketResponse(503, schedule));
    expect(ExchangeHolidayPort(exchange).daysOff(2027), throwsStateError);
  });
}
