import 'package:ledger_trade_costs/calc/charges.dart';
import 'package:test/test.dart';

void main() {
  test('the minimums default to NT\$20 and NT\$1 (D136)', () {
    expect(BrokerMinimums.standard.boardLot, defaultMinimumFee);
    expect(BrokerMinimums.standard.oddLot, defaultOddLotMinimumFee);
    expect(const BrokerMinimums(), BrokerMinimums.standard);
  });

  test('a minimum kept is held to nothing up to the highest', () {
    expect(BrokerMinimums.clamp(-5), 0);
    expect(BrokerMinimums.clamp(25), 25);
    expect(BrokerMinimums.clamp(highestMinimumFee + 1), highestMinimumFee);
  });

  test('the charges are worked out at the minimums set', () {
    final charges = const BrokerMinimums(boardLot: 30, oddLot: 5).charges(6000);
    expect(charges.discountBasisPoints, 6000);
    expect(charges.minimumFee.minorUnits, BigInt.from(30));
    expect(charges.oddLotMinimumFee.minorUnits, BigInt.from(5));
  });

  test('two minimums are equal by their values', () {
    const a = BrokerMinimums(boardLot: 30, oddLot: 5);
    const b = BrokerMinimums(boardLot: 30, oddLot: 5);
    const c = BrokerMinimums(boardLot: 30, oddLot: 6);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == c, isFalse);
    expect(a == Object(), isFalse);
  });
}
