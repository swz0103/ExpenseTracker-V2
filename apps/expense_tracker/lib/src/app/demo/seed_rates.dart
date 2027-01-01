import 'dart:math';

import 'package:core/time/utc_days.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../../core/time/app_clock.dart';
import '../../features/rates/model/rate_feed.dart';

/// The preview's rates: made up, about what each currency was worth in
/// December 2026, each on a slow wave of its own; nothing is downloaded.
final class DemoRates implements RatePort {
  const DemoRates({this.today = AppClock.today});

  final DateTime Function() today;

  static const _worth = {
    'JPY': 0.2042,
    'KRW': 0.02118,
    'CNY': 4.531,
    'HKD': 4.118,
    'MOP': 3.998,
    'THB': 0.9871,
    'VND': 0.001217,
    'SGD': 24.92,
    'MYR': 7.891,
    'IDR': 0.00191,
    'PHP': 0.5437,
    'INR': 0.3529,
    'EUR': 37.46,
    'GBP': 42.87,
    'CHF': 40.21,
    'CZK': 1.546,
    'SEK': 3.442,
    'NOK': 3.187,
    'DKK': 5.017,
    'PLN': 8.862,
    'TRY': 0.7314,
    'USD': 32.05,
    'CAD': 23.21,
    'MXN': 1.784,
    'AUD': 21.17,
    'NZD': 18.44,
  };

  @override
  Future<({List<RatesOn> days, bool old})> since(
    DateTime from,
    List<String> codes,
  ) async {
    final last = today();
    return (
      days: [
        for (
          var day = dayOf(from);
          !day.isAfter(last);
          day = day.add(const Duration(days: 1))
        )
          RatesOn(day, {
            for (final code in codes)
              if (_worth[code] case final worth?)
                code: worth * _wave(code, last.difference(day).inDays),
          }),
      ],
      old: false,
    );
  }

  @override
  Future<RatesOn> now(DateTime today, List<String> codes) async => RatesOn(
    today,
    {for (final code in codes) code: ?_worth[code]},
    at: {
      // A quarter past two in Taipei.
      for (final code in codes)
        code: today.add(const Duration(hours: 6, minutes: 15)),
    },
  );

  /// How far from its last worth [code] was [ago] days before: a wave over
  /// a season, with smaller ones on it; 1 today.
  static double _wave(String code, int ago) {
    final own = RatePlaces.all.indexOf(code);
    double at(int day) =>
        0.03 * sin(day / 61 + own) +
        0.007 * sin(day / 19 + own * 2) +
        0.003 * sin(day / 7.3 + own * 3) +
        0.0015 * sin(day / 1.9 + own * 5);
    return 1 + at(ago) - at(0);
  }
}
