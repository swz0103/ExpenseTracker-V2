import 'package:domain/investments.dart';
import 'package:test/test.dart';

void main() {
  const held = Holding(
    '2330',
    '台積電',
    shares: 1000,
    price: 612.5,
    cost: 500000,
    change: 3000,
    dividends: 4000,
    realized: -1500,
  );

  test('a holding is worth its shares at the close, its gain over cost', () {
    expect(held.value, 612500);
    expect(held.gain, 112500);
    expect(held.made, 2500);
  });

  test('a holding takes a new change, or new figures, keeping the rest', () {
    final moved = held.withChange(-200);
    expect(moved.change, -200);
    expect((moved.code, moved.name, moved.shares), ('2330', '台積電', 1000));
    expect((moved.price, moved.cost), (612.5, 500000));
    expect((moved.dividends, moved.realized), (4000, -1500));
    final same = held.copyWith();
    expect(
      (same.shares, same.price, same.cost, same.dividends, same.realized),
      (1000, 612.5, 500000, 4000, -1500),
    );
    final sold = held.copyWith(
      shares: 0,
      price: 600,
      cost: 0,
      dividends: 5000,
      realized: 99000,
    );
    expect(
      (sold.shares, sold.price, sold.cost, sold.dividends, sold.realized),
      (0, 600.0, 0, 5000, 99000),
    );
    expect(sold.change, 3000);
  });

  test('a lot counts whole shares, rounding its units half up', () {
    final day = DateTime.utc(2026, 3, 2);
    expect(Lot(day, 1000, 500000).shares, 1000);
    expect(Lot(day, 1000, 500000).units, BigInt.from(1000) * unitsPerShare);
    final half = unitsPerShare ~/ BigInt.two;
    final two = unitsPerShare * BigInt.two;
    expect(Lot.units(day, two + half, 1).shares, 3);
    expect(Lot.units(day, two + half - BigInt.one, 1).shares, 2);
    expect(Lot(day, 1, 1).isOpening, isFalse);
    expect(Lot(Lot.opening, 1, 1).isOpening, isTrue);
  });

  test("a price line keeps its closes and which points are months' "
      'averages', () {
    final day = DateTime.utc(2026, 1, 1);
    final line = PriceLine([(day, 10.5)], averages: {day});
    expect(line.single, (day, 10.5));
    expect(line.averages, {day});
    expect(PriceLine.none, isEmpty);
    expect(PriceLine.none.averages, isEmpty);
    expect(() => line.add((day, 1)), throwsUnsupportedError);
  });
}
