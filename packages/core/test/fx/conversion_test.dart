import 'package:core/fx/conversion.dart';
import 'package:test/test.dart';

/// The one conversion arithmetic (ARC-06, `currency-fx`).
void main() {
  test('NT\$ is itself, whatever the rate; a foreign amount needs one', () {
    expect(atHome(-1234, 'TWD', null), -1234);
    expect(atHome(1234, 'TWD', 99), 1234);
    expect(atHome(1234, 'USD', null), isNull);
  });

  test('minor units over the unit times the rate, rounded half away from '
      'zero once', () {
    // US$1.00 x 32.5 = 32.5 -> 33; -32.5 -> -33.
    expect(atHome(100, 'USD', 32.5), 33);
    expect(atHome(-100, 'USD', 32.5), -33);
    // US$1.00 x 32.4999 = 32.4999 -> 32.
    expect(atHome(100, 'USD', 32.4999), 32);
    // ¥1,000 (no decimals) x 0.2178 = 217.8 -> 218.
    expect(atHome(1000, 'JPY', 0.2178), 218);
    // A rate of nothing is a rate: nothing.
    expect(atHome(100, 'USD', 0), 0);
  });

  test('a rate below zero is no rate: refused, never turning the sign', () {
    expect(atHome(100, 'USD', -32), isNull);
    expect(atHome(100, 'USD', double.nan), isNull);
    expect(valueAtHome(100, 'USD', buying: -32, selling: null), isNull);
    expect(
      convertThroughHome(100, 'USD', 'JPY', fromRate: -32, intoRate: 0.2),
      isNull,
    );
    expect(
      convertThroughHome(100, 'USD', 'JPY', fromRate: 32, intoRate: -0.2),
      isNull,
    );
  });

  test('held at the buying rate, owed at the selling one, the buying rate '
      'standing in (D59)', () {
    expect(valuationRate(10, buying: 32, selling: 32.5), 32);
    expect(valuationRate(0, buying: 32, selling: 32.5), 32);
    expect(valuationRate(-10, buying: 32, selling: 32.5), 32.5);
    expect(valuationRate(-10, buying: 32, selling: null), 32);
    expect(valuationRate(-10, buying: null, selling: 32.5), 32.5);
    expect(valuationRate(10, buying: null, selling: 32.5), isNull);
    expect(valueAtHome(-10000, 'USD', buying: 32, selling: 32.5), -3250);
    expect(valueAtHome(10000, 'USD', buying: 32, selling: 32.5), 3200);
    expect(valueAtHome(10000, 'EUR', buying: null, selling: null), isNull);
  });

  test('one foreign currency into another through NT\$', () {
    // The same currency: the amount, rates or not.
    expect(
      convertThroughHome(5, 'USD', 'USD', fromRate: null, intoRate: null),
      5,
    );
    // Into NT\$: the from side alone.
    expect(
      convertThroughHome(100, 'USD', 'TWD', fromRate: 32, intoRate: null),
      32,
    );
    // NT\$32 into US$ at 32: US$1.00.
    expect(
      convertThroughHome(32, 'TWD', 'USD', fromRate: null, intoRate: 32),
      100,
    );
    // US$10.00 at 32 into ¥ at 0.2: NT\$320 / 0.2 = ¥1,600.
    expect(
      convertThroughHome(1000, 'USD', 'JPY', fromRate: 32, intoRate: 0.2),
      1600,
    );
    // Without a rate either side needs, or into one of nothing.
    expect(
      convertThroughHome(1000, 'USD', 'JPY', fromRate: null, intoRate: 0.2),
      isNull,
    );
    expect(
      convertThroughHome(1000, 'USD', 'JPY', fromRate: 32, intoRate: null),
      isNull,
    );
    expect(
      convertThroughHome(1000, 'USD', 'JPY', fromRate: 32, intoRate: 0),
      isNull,
    );
  });

  test('the smallest units in one of a currency', () {
    expect(unitOf('TWD'), 1);
    expect(unitOf('JPY'), 1);
    expect(unitOf('USD'), 100);
  });
}
