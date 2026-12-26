import 'package:core/foundation_values.dart';

import 'day_rates.dart' show rateRows, sixDigits;

/// What one unit of each currency was worth in NT$ on one [day]: to be
/// looked at and compared, so plain numbers, where an amount of the book
/// is worked out with the exact ones of `DayRates`.
final class RateDay {
  RateDay(this.day, Map<String, double> worth)
    : worth = Map.unmodifiable(worth);

  final BusinessDate day;
  final Map<String, double> worth;
}

/// Frankfurter's reply for a run of days (`MarketDataGateway.daysUri`): a
/// row for each currency and day, how much of it one euro was. The days in
/// NT$ through the euro's own rate, oldest first, none after [today],
/// Taipei's (D95). A day without the euro in NT$ is left out: the latest
/// has only some of the banks' rates until they have all written. Throws a
/// [FormatException] for anything else, or when no day is left.
List<RateDay> readRateDays(Object? decoded, {required BusinessDate today}) {
  final perEuro = <BusinessDate, Map<String, double>>{};
  for (final row in rateRows(decoded)) {
    if (row
        case {
          'base': 'EUR',
          'date': final String date,
          'quote': final String quote,
          'rate': final num rate,
        }
        when rate.isFinite && rate > 0) {
      final day = BusinessDate.parse(date);
      if (day.isAfter(today)) continue;
      (perEuro[day] ??= {})[quote] = rate.toDouble();
    } else {
      throw const FormatException('Unexpected rate row');
    }
  }
  final days = [
    for (final MapEntry(key: day, value: rates) in perEuro.entries)
      if (rates[Currency.ntd] case final euro?)
        RateDay(day, {
          'EUR': sixDigits(euro),
          for (final MapEntry(key: code, value: rate) in rates.entries)
            if (code != Currency.ntd) code: sixDigits(euro / rate),
        }),
  ]..sort((a, b) => a.day.compareTo(b.day));
  if (days.isEmpty) {
    throw const FormatException('No rate of the euro in NT dollars');
  }
  return days;
}
