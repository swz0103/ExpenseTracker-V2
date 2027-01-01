import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../support/fake_book.dart';

void main() {
  test('a span goes back from the last day, the day it begins on with it', () {
    final year = yearOfRates();
    expect(year.over(RateSpan.year).days, hasLength(365));
    expect(year.over(RateSpan.month).days.first.$1, DateTime.utc(2026, 11, 25));
    expect(
      year.over(RateSpan.quarter).days.first.$1,
      DateTime.utc(2026, 9, 25),
    );
    expect(
      year.over(RateSpan.halfYear).days.first.$1,
      DateTime.utc(2026, 6, 25),
    );
    final none = RateLine(const []);
    expect(none.over(RateSpan.month), same(none));
  });

  test('it moved from its first day to its last', () {
    final line = RateLine([
      (DateTime.utc(2026, 12, 1), 32),
      (DateTime.utc(2026, 12, 2), 40),
      (DateTime.utc(2026, 12, 3), 33.6),
    ]);
    expect(line.last, 33.6);
    expect(line.move, closeTo(0.05, 1e-9));
    expect(line.on(DateTime.utc(2026, 12, 2)), 40);
    expect(line.on(DateTime.utc(2026, 12, 4)), isNull);
    expect(line.on(null), isNull);
  });

  test('it ends as the latest days say, whatever it was read with', () {
    DateTime day(int d) => DateTime.utc(2026, 12, d);
    final line = RateLine([
      (day(15), 0.21),
      (day(18), 0.205),
      (day(24), 0.204),
      (day(25), 0.203),
      (day(26), 0.202),
    ], old: true);
    // The days in it as they say, one it has not, and none after them.
    final days = weekOfRates();
    final ended = line.endingAs(days, 'JPY');
    expect(ended.days, [(day(15), 0.21), (day(18), 0.2), (day(25), 0.198)]);
    expect(ended.last, days.worthOf('JPY'));
    expect(ended.old, isTrue);
    // Days read before today's came: today's are added.
    final early = RateLine([(day(15), 0.21), (day(17), 0.209)]);
    expect(early.endingAs(days, 'JPY').days.last, (day(25), 0.198));
    // Nothing known of it: the line as it is.
    expect(line.endingAs(days, 'EUR'), same(line));
  });

  test('a rate keeps its figures, a small currency by the thousand', () {
    (int, int) of(double worth) {
      final scale = RateScale.of(worth);
      return (scale.units, scale.decimals);
    }

    expect(of(32.05), (1, 2));
    expect(of(4.531), (1, 3));
    expect(of(0.2042), (1, 4));
    expect(of(0.00121), (1000, 3));
    expect(of(0.0004), (1000, 4));
    // Where one way of writing gives way to the next.
    expect(of(0.01), (1, 5));
    expect(of(0.02496), (1, 5));
    expect(of(0.1), (1, 4));
    expect(of(1), (1, 3));
    expect(of(10), (1, 2));
  });

  test('a chart places it finer than it is written, and says a round step '
      'with the decimals it needs', () {
    final yen = RateScale.of(0.2042);
    expect(yen.placed(0.20421), 204210);
    expect(yen.written(204210), closeTo(0.20421, 1e-12));
    expect(yen.decimalsOf(5000), 3);
    expect(yen.decimalsOf(100000), 1);
    expect(yen.decimalsOf(1000000), 0);
    expect(yen.decimalsOf(1), 6);
    final dong = RateScale.of(0.00121);
    expect(dong.placed(0.00121), 121000);
    expect(dong.written(121000), closeTo(1.21, 1e-12));
  });
}
