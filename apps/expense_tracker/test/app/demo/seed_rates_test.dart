import 'package:expense_tracker/src/app/demo/seed_rates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

void main() {
  final today = DateTime.utc(2026, 12, 25);
  final rates = DemoRates(today: () => today);

  test(
    'every place has its rate each day to today, the same every time',
    () async {
      final from = DateTime.utc(2026, 12, 15);
      final (:days, :old) = await rates.since(from, RatePlaces.all);
      expect(old, isFalse);
      expect((days.first.day, days.last.day, days.length), (from, today, 11));
      for (final on in days) {
        expect(on.worth.keys, unorderedEquals(RatePlaces.all));
      }
      final again = await rates.since(from, RatePlaces.all);
      expect(again.days.first.worth, days.first.worth);
    },
  );

  test('at the moment every place has its rate too, of today', () async {
    final now = await rates.now(today, RatePlaces.all);
    expect(now.day, today);
    expect(now.worth.keys, unorderedEquals(RatePlaces.all));
    expect(now.at.keys, unorderedEquals(RatePlaces.all));
    final (:days, old: _) = await rates.since(today, RatePlaces.all);
    expect(days.single.worth['JPY'], closeTo(now.worth['JPY']!, 1e-9));
  });

  test('a year moves, but not as no currency does', () async {
    final year = await rates.since(DateTime.utc(2025, 12, 25), ['JPY']);
    final worth = [for (final on in year.days) on.worth['JPY']!];
    expect(worth.toSet().length, greaterThan(300));
    for (final w in worth) {
      expect(w, closeTo(0.2042, 0.2042 * 0.1));
    }
  });
}
