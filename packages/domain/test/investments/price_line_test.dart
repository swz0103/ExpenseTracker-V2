import 'package:domain/investments.dart';
import 'package:test/test.dart';

void main() {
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

  group('a split (A56, F61)', () {
    DateTime day(int d) => DateTime.utc(2025, 6, d);
    List<double> closes(PriceLine line) => [
      for (final (_, close) in line) (close * 100).round() / 100,
    ];

    test('one share cut into four: the closes before are of a quarter', () {
      // 0050: 188.65 on its last day whole, 47.57 on its first cut up.
      final line = splitAdjusted(
        PriceLine([
          (day(9), 184.0),
          (day(10), 188.65),
          (day(18), 47.57),
          (day(19), 47.2),
        ]),
      );
      expect(closes(line), [46.0, 47.16, 47.57, 47.2]);
    });

    test('shares put together, one for seven', () {
      final line = splitAdjusted(
        PriceLine([(day(9), 3.5), (day(18), 25.0), (day(19), 24.8)]),
      );
      expect(closes(line), [24.5, 25.0, 24.8]);
    });

    test('a hard day, or no day\'s trading near a whole number, is none', () {
      for (final closed in [
        [100.0, 90.0, 81.0, 72.9],
        [100.0, 65.0, 66.0],
        [100.0, 40.5, 41.0],
        [0.0, 50.0, 51.0],
      ]) {
        final line = PriceLine([
          for (final (i, close) in closed.indexed) (day(i + 1), close),
        ]);
        expect(closes(splitAdjusted(line)), closed);
      }
    });

    test('a booked one says its own ratio, near the jump only', () {
      double booked(DateTime after, DateTime to) =>
          after == day(2) && to == day(3) ? 0.6 : 1;
      final line = splitAdjusted(
        PriceLine([(day(1), 30.0), (day(2), 30.0), (day(3), 51.0)]),
        booked: booked,
      );
      expect(closes(line), [50.0, 50.0, 51.0]);
      // Booked on a day the price did not jump: the price stands.
      expect(
        closes(
          splitAdjusted(
            PriceLine([(day(2), 30.0), (day(3), 30.3)]),
            booked: booked,
          ),
        ),
        [30.0, 30.3],
      );
      expect(
        closes(
          splitAdjusted(
            PriceLine([(day(2), 120.0), (day(3), 30.3)]),
            booked: booked,
          ),
        ),
        [30.0, 30.3],
      );
    });

    test('a month\'s average holds both sides of one: the line starts after '
        'it until the days are read', () {
      final averages = {for (var m = 4; m <= 7; m++) DateTime.utc(2025, m): m};
      final line = splitAdjusted(
        PriceLine([
          (DateTime.utc(2025, 4), 170.0),
          (DateTime.utc(2025, 5), 180.0),
          (DateTime.utc(2025, 6), 90.0),
          (DateTime.utc(2025, 7), 50.0),
          (DateTime.utc(2025, 8, 1), 51.0),
        ], averages: averages.keys.toSet()),
      );
      expect(closes(line), [50.0, 51.0]);
      expect(line.averages, averages.keys);
    });

    test('a line of a day or none is itself', () {
      final one = PriceLine([(day(1), 30.0)]);
      expect(splitAdjusted(one), same(one));
      expect(splitAdjusted(PriceLine.none), isEmpty);
    });
  });
}
