import 'package:ledger_entries/model/goal.dart';
import 'package:test/test.dart';

void main() {
  DateTime day(int month, int day) => DateTime.utc(2026, month, day);
  Goal goal({int opening = 0, List<GoalPut> puts = const []}) => Goal(
    id: 'g',
    name: '旅行',
    icon: 'plane',
    color: 0xFF4F7CAC,
    target: 1000,
    since: day(1, 1),
    due: day(12, 1),
    opening: opening,
    puts: puts,
  );

  test('it holds what it began with and all put in, less what was taken '
      'out', () {
    final g = goal(
      opening: 100,
      puts: [GoalPut(day(2, 1), 500), GoalPut(day(3, 1), -50)],
    );
    expect((g.saved, g.reached), (550, false));
    expect(goal(opening: 1000).reached, isTrue);
  });

  test('puts are kept by day, those of one day in the order given', () {
    final g = goal().withPuts([
      GoalPut(day(3, 2), 1),
      GoalPut(day(2, 2), 2),
      GoalPut(day(3, 2), 3),
    ]);
    expect([for (final p in g.puts) p.amount], [2, 1, 3]);
    expect(() => g.puts.clear(), throwsUnsupportedError);
  });

  test('ended and run again, it keeps all else', () {
    final was = goal(opening: 7, puts: [GoalPut(day(2, 1), 5)]);
    final ended = was.closedAt(day(6, 9));
    expect((ended.closed, ended.closedOn), (true, day(6, 9)));
    final again = ended.withPuts(ended.puts).closedAt(null);
    expect(again.closed, isFalse);
    expect(
      (again.id, again.name, again.icon, again.color, again.target),
      (was.id, was.name, was.icon, was.color, was.target),
    );
    expect(
      (again.since, again.due, again.opening, again.saved),
      (was.since, was.due, was.opening, 12),
    );
  });

  test('two puts of one day and amount are the same', () {
    final put = GoalPut(day(2, 1), 5);
    expect(put, GoalPut(day(2, 1), 5));
    expect(put.hashCode, GoalPut(day(2, 1), 5).hashCode);
    expect(put, isNot(GoalPut(day(2, 1), 6)));
    expect(put, isNot(GoalPut(day(2, 2), 5)));
  });
}
