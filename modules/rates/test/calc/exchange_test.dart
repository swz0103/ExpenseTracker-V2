import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

void main() {
  const thousand = Exchange(code: 'JPY');

  test('a sum of NT\$ is that much of the currency, or turned round, that '
      'much of it in NT\$', () {
    expect(thousand.sum, 1000);
    expect(thousand.at(0.2), 5000);
    expect(thousand.turned().at(0.2), 200);
  });

  test('turned round, or into another currency, the sum stays', () {
    final typed = thousand.of(1250);
    expect(typed.sum, 12.5);
    expect(
      typed.turned(),
      const Exchange(code: 'JPY', hundredths: 1250, back: true),
    );
    expect(typed.turned().turned(), typed);
    expect(typed.turned(back: false), typed);
    expect(typed.into('USD'), const Exchange(code: 'USD', hundredths: 1250));
  });

  test('two alike are the same one', () {
    expect(thousand, const Exchange(code: 'JPY', hundredths: 100000));
    expect(thousand.hashCode, const Exchange(code: 'JPY').hashCode);
    for (final other in [
      const Exchange(code: 'USD'),
      thousand.of(1),
      thousand.turned(),
    ]) {
      expect(other, isNot(thousand));
    }
  });
}
