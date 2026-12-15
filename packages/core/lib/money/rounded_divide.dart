/// The one rounding of a division in the books: half away from zero.
library;

/// [numerator] / [denominator] as a whole number, rounded half away from
/// zero: 7/2 is 4, -7/2 is -4, 10/3 is 3, -10/3 is -3. Throws on a zero
/// [denominator]. Every amount, quantity and share count that is divided
/// is rounded by this one rule (review 138 R138-3); the int twin for
/// ratios is `divideRounded` in `percent/percent.dart`.
BigInt roundedDivide(BigInt numerator, BigInt denominator) {
  if (denominator == BigInt.zero) {
    throw ArgumentError.value(denominator, 'denominator', 'is zero');
  }
  final n = numerator.abs();
  final d = denominator.abs();
  var quotient = n ~/ d;
  if (n.remainder(d) * BigInt.two >= d) quotient += BigInt.one;
  return numerator.isNegative != denominator.isNegative ? -quotient : quotient;
}
