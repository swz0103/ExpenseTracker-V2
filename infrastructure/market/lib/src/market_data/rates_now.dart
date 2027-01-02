import 'package:core/foundation_values.dart';

import 'day_rates.dart' show sixDigits;

/// What one unit of a currency is worth in NT\$ at this moment, and when
/// the trade it is from was, the older one of two: to be looked at, as
/// `RateDay`.
typedef RateNow = ({double worth, UtcInstant at});

/// RTER's reply (即匯站, `MarketDataGateway.nowUri`): what one US dollar is
/// in each currency and when, by pair (`USDTWD`). Each is turned into NT\$
/// through the dollar's own rate, as of the earlier of the two trades, so
/// it is never told to be newer than what it is made of; one older than
/// [maximumAge] at [now], such as of a currency long gone, or that does
/// not read, is left out alone. Throws a [FormatException] without the
/// dollar in NT\$.
Map<String, RateNow> readRatesNow(
  Object? decoded, {
  required UtcInstant now,
  required Duration maximumAge,
}) {
  if (decoded is! Map<String, Object?>) {
    throw const FormatException('Expected pairs');
  }
  final trades = {
    for (final MapEntry(key: pair, :value) in decoded.entries)
      if (pair.length == 6 && pair.startsWith('USD'))
        pair.substring(3): ?_trade(value, now: now, maximumAge: maximumAge),
  };
  final dollar = trades.remove(Currency.ntd);
  if (dollar == null) {
    throw const FormatException('No rate of the dollar in NT dollars');
  }
  return {
    for (final MapEntry(key: code, value: (:worth, :at)) in trades.entries)
      code: (
        worth: sixDigits(dollar.worth / worth),
        at: at.value.isBefore(dollar.at.value) ? at : dollar.at,
      ),
    'USD': dollar,
  };
}

/// One pair's rate and when; null for one too old or that does not read.
RateNow? _trade(
  Object? pair, {
  required UtcInstant now,
  required Duration maximumAge,
}) {
  if (pair case {'Exrate': final num rate, 'UTC': final String at}
      when rate.isFinite && rate > 0) {
    final when = _instant(at);
    if (when == null) return null;
    final age = now.value.difference(when.value);
    // A little ahead is the two clocks' difference.
    return age > maximumAge || age < const Duration(minutes: -10)
        ? null
        : (worth: rate.toDouble(), at: when);
  }
  return null;
}

/// 「2027-01-01 06:09:48」, in UTC; null for anything else.
UtcInstant? _instant(String text) {
  try {
    return UtcInstant.parse('${text.replaceFirst(' ', 'T')}Z');
  } on FormatException {
    // A pair without a moment of its own costs only itself.
    return null;
  }
}
