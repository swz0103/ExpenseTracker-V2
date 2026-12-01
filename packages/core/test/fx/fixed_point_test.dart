import 'package:core/fx/fixed_point.dart';
import 'package:test/test.dart';

void main() {
  test('a rate is taken to steps of 1/1,000,000', () {
    expect(rateScale, 1000000);
    // 32.1125 * 1,000,000 = 32,112,500.
    expect(scaledRate(32.1125), BigInt.from(32112500));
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
