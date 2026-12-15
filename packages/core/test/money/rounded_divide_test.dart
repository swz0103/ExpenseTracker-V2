import 'package:core/money/rounded_divide.dart';
import 'package:core/percent/percent.dart';
import 'package:test/test.dart';

/// The copies `roundedDivide` replaced (review 138 R138-3), as they were
/// written, to show it gives what each gave for what its callers pass.
BigInt _absThenSign(BigInt n, BigInt d) {
  // Money.quantizeRatio, Fraction.toMinor (d > 0).
  final scaled = n.abs();
  var units = scaled ~/ d;
  if (scaled.remainder(d) * BigInt.two >= d) units += BigInt.one;
  return n.isNegative ? -units : units;
}

// wholeUnits, sharesHeld, roundedQuotient's halfUp (n >= 0, d > 0).
BigInt _halfUp(BigInt n, BigInt d) => (n * BigInt.two + d) ~/ (d * BigInt.two);

BigInt _domainCopy(BigInt n, BigInt d) {
  // holding.dart and lot_math.dart's _divideRounded.
  final quotient = n ~/ d;
  return n.remainder(d) * BigInt.two >= d ? quotient + BigInt.one : quotient;
}

BigInt _b(int v) => BigInt.from(v);

void main() {
  test('half away from zero, either sign', () {
    expect(roundedDivide(_b(7), _b(2)), _b(4));
    expect(roundedDivide(_b(-7), _b(2)), _b(-4));
    expect(roundedDivide(_b(7), _b(-2)), _b(-4));
    expect(roundedDivide(_b(-7), _b(-2)), _b(4));
    expect(roundedDivide(_b(10), _b(3)), _b(3));
    expect(roundedDivide(_b(-10), _b(3)), _b(-3));
    expect(roundedDivide(_b(1), _b(3)), BigInt.zero);
    expect(roundedDivide(_b(-1), _b(3)), BigInt.zero);
    expect(roundedDivide(BigInt.zero, _b(5)), BigInt.zero);
    expect(() => roundedDivide(_b(1), BigInt.zero), throwsArgumentError);
  });

  test('gives what every copy gave for what its callers pass', () {
    for (var d = 1; d <= 40; d++) {
      for (var n = -300; n <= 300; n++) {
        final got = roundedDivide(_b(n), _b(d));
        expect(got, _absThenSign(_b(n), _b(d)), reason: '$n/$d');
        expect(got.toInt(), divideRounded(n, d), reason: '$n/$d int');
        if (n >= 0) {
          expect(got, _halfUp(_b(n), _b(d)), reason: '$n/$d');
          expect(got, _domainCopy(_b(n), _b(d)), reason: '$n/$d');
        }
      }
    }
    // Past an int: a quantity's units and a big amount.
    final big = BigInt.parse('123456789012345678901234567');
    expect(roundedDivide(big, _b(1000)), _halfUp(big, _b(1000)));
  });

  test('the domain copies took a negative toward zero; the one rule does '
      'not (no caller passed one)', () {
    expect(_domainCopy(_b(-7), _b(2)), _b(-3));
    expect(roundedDivide(_b(-7), _b(2)), _b(-4));
  });
}
