import 'package:core/money/rounded_divide.dart';
import 'package:core/percent/percent.dart';
import 'package:test/test.dart';

void main() {
  test('divideRounded: half away from zero', () {
    // 7 / 2 = 3.5 -> 4; -7 / 2 = -3.5 -> -4; 10 / 3 = 3.33 -> 3.
    expect(divideRounded(7, 2), 4);
    expect(divideRounded(-7, 2), -4);
    expect(divideRounded(7, -2), -4);
    expect(divideRounded(10, 3), 3);
    expect(divideRounded(0, 5), 0);
    expect(() => divideRounded(1, 0), throwsArgumentError);
  });

  test('percent: a whole percent', () {
    // 1 / 3 = 33.3% -> 33; 1 / 8 = 12.5% -> 13; 2 / 3 = 66.7% -> 67.
    expect(percent(1, 3), 33);
    expect(percent(1, 8), 13);
    expect(percent(2, 3), 67);
    // 50,174 / 50,000 = 100.348% -> 100.
    expect(percent(50174, 50000), 100);
    expect(percent(5, 0), 0);
  });

  test('percentTenths: one decimal', () {
    // 9 / 1000 = 0.9% -> 9 tenths, not truncated to 0.
    expect(percentTenths(9, 1000), 9);
    // 1 / 3 = 33.33% -> 333; -1 / 8 = -12.5% -> -125.
    expect(percentTenths(1, 3), 333);
    expect(percentTenths(-1, 8), -125);
    // 1 / 16 = 6.25% -> 63 (6.3%), half away from zero.
    expect(percentTenths(1, 16), 63);
    expect(percentTenths(1, 0), 0);
  });

  test('ratioTenths: a ratio held as a double', () {
    // 0.1234 = 12.34% -> 123; 0.0125 = 1.25% -> 13; -0.00949 -> -0.9%.
    expect(ratioTenths(0.1234), 123);
    expect(ratioTenths(0.0125), 13);
    expect(ratioTenths(-0.00949), -9);
    expect(ratioTenths(0), 0);
  });

  test('isOver compares the amounts, not a rounded percent', () {
    // 50,174 of 50,000 rounds to 100% but is over.
    expect(isOver(50174, 50000), isTrue);
    expect(isOver(50000, 50000), isFalse);
    expect(isOver(49999, 50000), isFalse);
  });

  test('rateText: a rate in hundredths as shown', () {
    expect(rateText(215), '2.15');
    expect(rateText(205), '2.05');
    expect(rateText(210), '2.1');
    expect(rateText(300), '3');
    expect(rateText(null), '');
  });

  test('rateText: a rate below zero keeps its figures and takes a sign', () {
    // -0.05% and -2.15%, not 0.95 and -2.85 (floor division and modulo
    // of a negative).
    expect(rateText(-5), '-0.05');
    expect(rateText(-215), '-2.15');
    expect(rateText(-210), '-2.1');
    expect(rateText(-300), '-3');
  });

  test('the parts of a whole come to 100% all told, each within a tenth of '
      'its own', () {
    expect(partTenths([1, 1, 1]), [334, 333, 333]);
    expect(partTenths([750, 250]), [750, 250]);
    // Each on its own, they come to 100.1%.
    final parts = [34188, 25803, 22454, 19992, 11699];
    final whole = parts.fold(0, (a, b) => a + b);
    expect(
      parts.map((p) => percentTenths(p, whole)).fold(0, (a, b) => a + b),
      1001,
    );
    expect(partTenths(parts).fold(0, (a, b) => a + b), 1000);
    for (final parts in [
      [1],
      [999999, 1],
      [0, 5],
      [for (var i = 1; i <= 37; i++) i * i * 7919 % 1009 + 1],
    ]) {
      final tenths = partTenths(parts);
      final whole = parts.fold(0, (a, b) => a + b);
      expect(tenths.fold(0, (a, b) => a + b), 1000, reason: '$parts');
      for (final (i, part) in parts.indexed) {
        expect((tenths[i] - part * 1000 / whole).abs(), lessThan(1));
      }
    }
    expect(partTenths([0, 0]), [0, 0]);
    expect(partTenths([]), isEmpty);
  });

  test('divideRounded rounds as roundedDivide does, the one rule', () {
    for (var n = -41; n <= 41; n++) {
      for (final d in [-7, -4, -2, -1, 1, 2, 3, 4, 7, 10]) {
        expect(
          divideRounded(n, d),
          roundedDivide(BigInt.from(n), BigInt.from(d)).toInt(),
          reason: '$n / $d',
        );
      }
    }
  });
}
