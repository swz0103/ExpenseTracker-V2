import 'package:core/money/price.dart';
import 'package:test/test.dart';

void main() {
  test('a price is taken to 1/10,000', () {
    // 662.05 x 10,000 = 6,620,500; 0.15 x 10,000 = 1,500.
    expect(scaledPrice(662.05), 6620500);
    expect(scaledPrice(0.15), 1500);
    expect(priceScale, 10000);
  });

  test('a product on a half rounds as written, not as a double holds it', () {
    // 2,730 x 662.05 = 1,807,396.5 -> 1,807,397; as doubles it was
    // 1,807,396.4999999998 and rounded down.
    expect(timesPrice(2730, 662.05), 1807397);
    expect(timesPrice(-2730, 662.05), -1807397);
    // 3 x 0.15 = 0.45 -> 0; 50 x 12.01 = 600.5 -> 601.
    expect(timesPrice(3, 0.15), 0);
    expect(timesPrice(50, 12.01), 601);
  });

  test('a price a double holds just below is rounded, not cut ', () {
    // 1.005 × 10,000 is 10,049.999999999998 as doubles: 10,050 steps.
    expect(scaledPrice(1.005), 10050);
  });

  test('a price finer than 1/10,000 counts in full, as written', () {
    // 1,000,000 x 0.00001234 = 12.34 -> 12, not 0 from a price cut to
    // 1/10,000 first.
    expect(timesPrice(1000000, 0.00001234), 12);
    // 30,000 x 0.00005 = 1.5 -> 2; -1.5 -> -2.
    expect(timesPrice(30000, 0.00005), 2);
    expect(timesPrice(-30000, 0.00005), -2);
    // 3 x 0.00005 = 0.00015: below one unit, 0.
    expect(timesPrice(3, 0.00005), 0);
    // 1e-7 is written in exponent form: 20,000,000 x 1e-7 = 2.
    expect(timesPrice(20000000, 1e-7), 2);
    // 1e22 is written so too; no int holds it, and the most one holds
    // stands for it rather than a figure gone round.
    expect(timesPrice(1, 1e22), 0x7FFFFFFFFFFFFFFF);
    expect(timesPrice(0, 1e22), 0);
    expect(() => timesPrice(1, double.nan), throwsArgumentError);
  });
}
