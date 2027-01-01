import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:ledger_rates/ledger_rates.dart' show RatesOn;
import 'package:market/market_data.dart';

import '../../features/rates/model/rate_feed.dart';

/// [RatePort] on the phone: the central banks' rates of each day, as
/// Frankfurter gathers them, and those of the moment, as RTER does.
final class GatewayRatePort implements RatePort {
  const GatewayRatePort(this._gateway);

  final MarketDataGateway _gateway;

  @override
  Future<({List<RatesOn> days, bool old})> since(
    DateTime from,
    List<String> codes,
  ) async {
    final result = await _gateway.rateDays(codes, BusinessDate.of(from));
    final days = result.value;
    if (days == null) {
      // Exception to error data: a MarketState's name.
      throw StateError('The rates could not be read: ${result.state}');
    }
    return (
      days: [for (final on in days) RatesOn(on.day.asUtcMidnight, on.worth)],
      old: result.state != MarketState.available,
    );
  }

  @override
  Future<RatesOn> now(DateTime today, List<String> codes) async {
    final result = await _gateway.ratesNow();
    final rates = result.value;
    // Those of an earlier time are kept already, with when they were.
    if (rates == null || result.state != MarketState.available) {
      // Exception to error data: a MarketState's name.
      throw StateError('The rates now could not be read: ${result.state}');
    }
    return RatesOn(
      today,
      {for (final code in codes) code: ?rates[code]?.worth},
      at: {for (final code in codes) code: ?rates[code]?.at.value},
    );
  }
}
