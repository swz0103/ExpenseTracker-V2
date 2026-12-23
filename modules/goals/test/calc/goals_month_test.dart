import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goals_month.dart';

import '../support/goals.dart';

void main() {
  final today = day(2026, 12, 22);
  GoalsMonth of(List<Goal> goals) => GoalsMonth(goals, today);

  final trip = goalOf(
    id: 'trip',
    target: 60000,
    since: (2026, 12),
    due: (2027, 5),
    puts: [(day(2026, 12, 3), 4000)],
  );
  final car = goalOf(
    id: 'car',
    target: 24000,
    since: (2026, 12),
    due: (2027, 3),
    puts: [(day(2026, 12, 4), 9000)],
  );
  final rainy = goalOf(
    id: 'rainy',
    target: 100000,
    opening: 50000,
    since: (2026, 1),
    puts: [(day(2026, 12, 5), 1000)],
  );

  test('the one due first at the top, those with no month last', () {
    final month = of([rainy, trip, car]);
    expect(
      [for (final p in month.running) p.goal.id],
      ['car', 'trip', 'rainy'],
    );
    expect(month.main?.goal.id, 'car');
    expect((month.isEmpty, of(const []).isEmpty), (false, true));
  });

  test('what the month asks for, and what is left of it, goal by goal', () {
    final month = of([rainy, trip, car]);
    // 10,000 and 6,000; the 3,000 over in the car makes up for no trip.
    expect((month.need, month.left, month.put), (16000, 6000, 10000));
    expect(month.extra, 3000 + 1000);
    expect(month.share, 10000 / 16000);
    expect(
      [for (final (p, left) in month.shares) (p.goal.id, left)],
      [('trip', 6000)],
    );
  });

  test('a goal come to its target this month still counts its share', () {
    final done = goalOf(
      target: 5000,
      since: (2026, 12),
      due: (2026, 12),
      puts: [(day(2026, 12, 9), 5000)],
    );
    final month = of([done]);
    expect((month.need, month.left, month.put), (5000, 0, 5000));
    expect(month.running, isEmpty);
    expect(month.finished, hasLength(1));
  });

  test('nothing asked is all of it put in', () {
    expect((of([rainy]).need, of([rainy]).share), (0, 1));
  });

  test('those finished, the latest first; an ended one holds no money', () {
    final early = goalOf(
      id: 'early',
      target: 100,
      since: (2026, 1),
      puts: [(day(2026, 2, 1), 100)],
    );
    final ended = goalOf(
      id: 'ended',
      target: 900,
      opening: 300,
    ).closedAt(day(2026, 11, 1));
    final start = goalOf(id: 'start', target: 5, opening: 5, since: (2026, 5));
    final month = of([early, ended, start, trip]);
    expect(
      [for (final p in month.finished) p.goal.id],
      ['ended', 'start', 'early'],
    );
    expect(month.held, 4000 + 100 + 5);
  });
}
