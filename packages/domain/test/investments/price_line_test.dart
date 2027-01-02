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

  group('a split', () {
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

    test('read off the prices alone, it is told by its day and how many one '
        'became; one booked is not, nor shares put together', () {
      // The closes before and the reference prices after of three changes of
      // par value, as the exchange over the counter has them: 5314 into 20,
      // 8932 into 2, 3086 into 10.
      for (final (before, after, into) in [
        (1390.0, 69.5, 20),
        (199.5, 99.75, 2),
        (325.0, 32.5, 10),
      ]) {
        final closed = PriceLine([(day(10), before), (day(18), after)]);
        final line = splitAdjusted(closed);
        expect(line.splits, [(day: day(18), into: into)]);
        expect(closes(line).first, closeTo(after, 0.01));
        expect(
          splitAdjusted(closed, booked: (_, _) => into.toDouble()).splits,
          isEmpty,
        );
      }
      final joined = PriceLine([(day(9), 3.5), (day(18), 25.0)]);
      expect(splitAdjusted(joined).splits, isEmpty);
      // Two of them, the older first.
      final twice = PriceLine([
        (day(1), 100.0),
        (day(2), 50.0),
        (day(3), 50.0),
        (day(4), 12.5),
      ]);
      expect(splitAdjusted(twice).splits, [
        (day: day(2), into: 2),
        (day: day(4), into: 4),
      ]);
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
