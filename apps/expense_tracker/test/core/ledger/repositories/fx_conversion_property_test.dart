import 'dart:math';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/core/ledger/repositories/market_data_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fuzz.dart';
import '../services/old_worth.dart';

/// ARC-06 (`currency-fx`): the market repository's conversions are
/// core's (`package:core/fx/conversion.dart`), the one conversion
/// arithmetic; over random boards (rates missing, of nothing, tiny or
/// large, selling ones or not, dated tables kept or stale) and amounts
/// in currencies of 0 and 2 decimals, each gives what the repository's
/// own arithmetic gave.
void main() {
  const codes = ['TWD', 'USD', 'JPY', 'EUR', 'KRW', 'GBP', 'ZZZ'];
  for (var seed = 0; seed < fuzzSeeds * 4; seed++) {
    test('seed $seed: every conversion is what it was', () {
      final random = Random(20261217 + seed);
      double rate() => switch (random.nextInt(8)) {
        0 => 0,
        1 => 0.000001 * (1 + random.nextInt(9)),
        2 => 99999.999999,
        _ => random.nextInt(4000000) / 100000,
      };
      Map<String, double> board() => {
        for (final c in codes.skip(1))
          if (random.nextInt(3) != 0) c: rate(),
      };
      final today = DateTime.utc(2026, 10, 1 + random.nextInt(60));
      Map<String, Map<BusinessDate, double>> dated() => {
        for (final c in codes.skip(1))
          if (random.nextBool())
            c: {
              for (var i = 0; i < 1 + random.nextInt(4); i++)
                BusinessDate.of(
                  today.subtract(Duration(days: random.nextInt(120) - 10)),
                ): rate(),
            },
      };
      final market = MarketDataRepository(
        rates: board(),
        sellRates: board(),
        history: MarketHistory(
          buying: DatedFigures(dated()),
          selling: DatedFigures(dated()),
        ),
        today: random.nextBool() ? () => today : null,
      );
      for (var i = 0; i < 300; i++) {
        final from = codes[random.nextInt(codes.length)];
        final to = codes[random.nextInt(codes.length)];
        final amount = switch (random.nextInt(4)) {
          0 => 0,
          1 => random.nextInt(201) - 100,
          _ => random.nextInt(2000000000) - 1000000000,
        };
        final day = today.subtract(Duration(days: random.nextInt(150) - 20));
        final at = '$amount $from>$to $day';
        expect(
          market.toHome(amount, from),
          oldToHome(market, amount, from),
          reason: 'toHome $at',
        );
        expect(
          market.valueAtHome(amount, from),
          oldValueAtHome(market, amount, from),
          reason: 'valueAtHome $at',
        );
        expect(
          market.convert(amount, from, to),
          oldConvert(market, amount, from, to),
          reason: 'convert $at',
        );
        expect(
          market.toHomeOn(amount, from, day),
          oldToHomeOn(market, amount, from, day),
          reason: 'toHomeOn $at',
        );
        expect(
          market.valueAtHomeOn(amount, from, day),
          oldValueAtHomeOn(market, amount, from, day),
          reason: 'valueAtHomeOn $at',
        );
        expect(
          market.convertOn(amount, from, to, day),
          oldConvertOn(market, amount, from, to, day),
          reason: 'convertOn $at',
        );
      }
    });
  }
}
