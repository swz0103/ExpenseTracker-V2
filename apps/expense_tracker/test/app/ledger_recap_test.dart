import 'package:core/foundation_values.dart' show YearMonth;
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_recap.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/ledger_recap.dart';

import '../baseline/baseline_ledger.dart';
import '../support/goals.dart';

/// 月結回顧 reads the app's own book.
void main() {
  final september = YearMonth(2026, 9);

  test("a month's entries, and each category as the book draws it", () {
    final ledger = demoLedger(today: day(2026, 10, 2));
    final reads = LedgerRecap(ledger);
    final entries = reads.inMonth(2026, 9);
    expect(entries, isNotEmpty);
    expect({for (final e in entries) (e.date.year, e.date.month)}, {(2026, 9)});
    final food = ledger.category(starterFood);
    expect(reads.category(starterFood), (icon: food.icon, color: food.color));
    expect(reads.parentOf(starterFood), isNull);
    ledger.categoryCommands.addCategory(
      Category('早餐', 'food', 0xFF123456, parent: starterFood),
    );
    expect(reads.parentOf('早餐'), starterFood);
    expect(hasRecap(reads, september, ledger.today), isTrue);
    expect(hasRecap(reads, YearMonth(2020, 1), ledger.today), isFalse);
  });

  group('the goals as the month ended', () {
    List<RecapGoal> of(List<Goal> goals) {
      final ledger = ledgerOf(today: day(2026, 10, 2));
      goals.forEach(ledger.goalCommands.save);
      return LedgerRecap(ledger).goalsBy(september);
    }

    Goal since(
      String id,
      DateTime since, {
      List<GoalPut> puts = const [],
      DateTime? due,
      DateTime? closedOn,
    }) => Goal(
      id: id,
      name: id,
      icon: 'plane',
      color: 0xFF4F7CAC,
      target: 1000,
      since: since,
      due: due,
      puts: puts,
      closedOn: closedOn,
    );

    test('what was put in since is not counted, nor is one set in later', () {
      final goal = of([
        since(
          'trip',
          day(2026, 8, 1),
          due: day(2026, 12, 1),
          puts: [
            GoalPut(day(2026, 8, 31), 100),
            GoalPut(day(2026, 9, 1), 200),
            GoalPut(day(2026, 9, 30), -50),
            GoalPut(day(2026, 10, 1), 400),
          ],
        ),
        goalOf('later'),
      ]).single;
      expect((goal.name, goal.saved, goal.put), ('trip', 250, 150));
      expect((goal.percent, goal.target), (25, 1000));
      // October to December, as of the first of October.
      expect(goal.monthly, 250);
      expect(goal.late, isFalse);
    });

    test(
      'one closed by then is over; one closed since was still under way',
      () {
        expect(
          [
            for (final goal in of([
              since('over', day(2026, 8, 1), closedOn: day(2026, 9, 30)),
              since('since', day(2026, 8, 1), closedOn: day(2026, 10, 1)),
            ]))
              goal.name,
          ],
          ['since'],
        );
      },
    );

    test('one that came to its target in the month is news; one long there '
        'is not', () {
      final goals = of([
        since(
          'before',
          day(2026, 7, 1),
          puts: [GoalPut(day(2026, 8, 31), 1000)],
        ),
        since('now', day(2026, 7, 1), puts: [GoalPut(day(2026, 9, 5), 1000)]),
        since('late', day(2026, 7, 1), due: day(2026, 9, 1)),
      ]);
      expect(
        [for (final goal in goals) (goal.name, goal.late)],
        [('late', true), ('now', false)],
      );
      expect(goals.last.percent, 100);
    });
  });
}
