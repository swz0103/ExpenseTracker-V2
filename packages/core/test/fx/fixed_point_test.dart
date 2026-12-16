import 'dart:math';

import 'package:core/foundation_values.dart';
import 'package:core/fx/fixed_point.dart';
import 'package:test/test.dart';

void main() {
  test('a rate is taken to steps of 1/1,000,000', () {
    expect(rateScale, 1000000);
    // 32.1125 * 1,000,000 = 32,112,500.
    expect(scaledRate(32.1125), BigInt.from(32112500));
  });

  test('a board rate kept as a double comes back exact to the step', () {
    // The bank's board is read as FxRate (whole numbers over whole
    // numbers) and kept as a double: numerator / denominator. Every sum
    // first takes it back to steps of 1/1,000,000 (scaledRate), so for
    // any rate of up to six decimals (the board writes four or five)
    // the double loses nothing a sum sees (ARC-03).
    final random = Random(20261210);
    final rates = [
      '0.000001',
      '0.0001',
      '0.2178',
      '1',
      '31.545',
      '32.1125',
      '4.43251',
      '99999.999999',
      for (var i = 0; i < 20000; i++)
        '${random.nextInt(100000)}.'
            '${random.nextInt(1000000).toString().padLeft(6, '0')}',
    ];
    for (final text in rates) {
      final rate = FxRate.parse(
        Currency.of('USD'),
        Currency.of(Currency.ntd),
        text,
      );
      final exact = rate.numerator * BigInt.from(rateScale) ~/ rate.denominator;
      expect(
        scaledRate(rate.numerator / rate.denominator),
        exact,
        reason: text,
      );
    }
  });

  test('a quotient is rounded half away from zero', () {
    // 7 / 2 = 3.5 -> 4; -7 / 2 = -3.5 -> -4.
    expect(roundedBigQuotient(BigInt.from(7), BigInt.two), 4);
    expect(roundedBigQuotient(BigInt.from(-7), BigInt.two), -4);
    // 10 / 4 = 2.5 -> 3; 9 / 4 = 2.25 -> 2.
    expect(roundedBigQuotient(BigInt.from(10), BigInt.from(4)), 3);
    expect(roundedBigQuotient(BigInt.from(9), BigInt.from(4)), 2);
  });
}
