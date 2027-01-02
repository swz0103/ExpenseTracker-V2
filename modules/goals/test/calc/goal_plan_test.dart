import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';

import '../support/goals.dart';

void main() {
  final today = day(2026, 12, 22);

  group('what a month needs', () {
    test('the rest over the months left, this one counted, rounded up', () {
      final plan = GoalPlan(
        goalOf(target: 100000, since: (2026, 12), due: (2027, 6)),
        today,
      );
      expect(plan.monthsLeft, 7);
      expect(plan.monthly, 14286);
      expect(plan.leftThisMonth, 14286);
    });

    test('stays the same as money goes in, and only what is left falls', () {
      final plan = GoalPlan(
        goalOf(
          target: 60000,
          since: (2026, 11),
          due: (2027, 4),
          puts: [(day(2026, 11, 30), 10000), (day(2026, 12, 5), 4000)],
        ),
        today,
      );
      expect(plan.monthly, 10000);
      expect((plan.putThisMonth, plan.leftThisMonth), (4000, 6000));
    });

    test('more than the share leaves nothing more to put in', () {
      final plan = GoalPlan(
        goalOf(
          target: 60000,
          since: (2026, 12),
          due: (2027, 5),
          puts: [(day(2026, 12, 5), 25000)],
        ),
        today,
      );
      expect((plan.monthly, plan.leftThisMonth), (10000, 0));
    });

    test('in its last month it needs all that is left', () {
      final plan = GoalPlan(
        goalOf(target: 5000, since: (2026, 10), due: (2026, 12)),
        today,
      );
      expect((plan.monthsLeft, plan.monthly), (1, 5000));
    });

    test('none with no month due, nor once the month is over', () {
      final open = GoalPlan(goalOf(target: 5000), today);
      expect(
        (open.monthsLeft, open.monthly, open.leftThisMonth),
        (null, null, 0),
      );
      final over = GoalPlan(
        goalOf(target: 5000, since: (2026, 1), due: (2026, 11)),
        today,
      );
      expect((over.monthsLeft, over.monthly, over.leftThisMonth), (0, null, 0));
    });

    test('one ended asks for nothing, however short it stopped', () {
      final plan = GoalPlan(
        goalOf(
          target: 60000,
          since: (2026, 11),
          due: (2027, 4),
        ).closedAt(day(2026, 12, 1)),
        today,
      );
      expect((plan.asks, plan.monthly, plan.leftThisMonth), (false, 0, 0));
    });

    test('money taken out this month is spread over the months left', () {
      final plan = GoalPlan(
        goalOf(
          target: 60000,
          since: (2026, 11),
          due: (2027, 4),
          puts: [(day(2026, 11, 3), 10000), (day(2026, 12, 3), -2000)],
        ),
        today,
      );
      // 52,000 over five months, not the 2,000 on top of the share.
      expect((plan.monthly, plan.leftThisMonth), (10400, 10400));
    });
  });

  group('whether it keeps up', () {
    GoalStanding at(int put, {(int, int)? due = const (2027, 1)}) => GoalPlan(
      goalOf(
        target: 40000,
        since: (2026, 10),
        due: due,
        puts: [(day(2026, 10, 15), put)],
      ),
      today,
    ).standing;

    test('against the plan as last month ended: 20,000 of 40,000', () {
      expect(at(20000), isA<GoalOnTrack>());
      expect(at(19999), isA<GoalBehind>().having((s) => s.by, 'by', 1));
      expect(at(5000, due: null), isA<GoalOpenEnded>());
    });

    test('a goal set this month is not behind', () {
      final plan = GoalPlan(
        goalOf(target: 40000, since: (2026, 12), due: (2027, 1)),
        today,
      );
      expect(plan.standing, isA<GoalOnTrack>());
    });

    test('the month it was set in is not held against it by itself: it may '
        'have been set on the last day', () {
      final goal = goalOf(target: 120000, since: (2026, 12), due: (2027, 11));
      GoalPlan on(DateTime today) => GoalPlan(goal, today);
      expect(on(day(2026, 12, 31)).standing, isA<GoalOnTrack>());
      expect(on(day(2027, 1, 1)).standing, isA<GoalOnTrack>());
      expect(on(day(2027, 1, 31)).standing, isA<GoalOnTrack>());
      // What a month needs is worked out as before: 120,000 over eleven.
      expect(on(day(2027, 1, 1)).monthly, 10910);
      // With a whole month over, both count.
      expect(
        on(day(2027, 2, 1)).standing,
        isA<GoalBehind>().having((s) => s.by, 'by', 20000),
      );
    });

    test('a goal for the month it was set in alone is overdue after it', () {
      final goal = goalOf(target: 1000, since: (2026, 11), due: (2026, 11));
      final plan = GoalPlan(goal, today);
      expect(plan.standing, isA<GoalOverdue>());
      expect(plan.marks.every((m) => m.late), isTrue);
    });

    test('once its month is over, the rest is overdue', () {
      final plan = GoalPlan(
        goalOf(
          target: 40000,
          since: (2026, 8),
          due: (2026, 11),
          puts: [(day(2026, 9, 1), 30000)],
        ),
        today,
      );
      expect(
        plan.standing,
        isA<GoalOverdue>().having((s) => s.left, 'left', 10000),
      );
    });

    test('what it started with is where the plan starts', () {
      final plan = GoalPlan(
        goalOf(
          target: 40000,
          opening: 20000,
          since: (2026, 10),
          due: (2027, 1),
        ),
        today,
      );
      expect(plan.plannedBy(YearMonth(2026, 10)), 25000);
      expect(plan.plannedBy(YearMonth(2026, 9)), 20000);
      expect(plan.plannedBy(YearMonth(2027, 9)), 40000);
      expect(plan.standing, isA<GoalBehind>().having((s) => s.by, 'by', 10000));
    });

    test('reached on the day it came to its target, and ended on its day', () {
      final goal = goalOf(
        target: 1000,
        since: (2026, 8),
        puts: [
          (day(2026, 9, 1), 1000),
          (day(2026, 9, 9), -10),
          (day(2026, 10, 2), 10),
        ],
      );
      expect(
        GoalPlan(goal, today).standing,
        isA<GoalReached>().having((s) => s.on, 'on', day(2026, 10, 2)),
      );
      expect(
        GoalPlan(goalOf(target: 1000, opening: 1000), today).standing,
        isA<GoalReached>().having((s) => s.on, 'on', null),
      );
      expect(
        GoalPlan(goal.closedAt(day(2026, 12, 1)), today).standing,
        isA<GoalClosed>().having((s) => s.on, 'on', day(2026, 12, 1)),
      );
    });
  });

  group('at the pace of late', () {
    GoalPlan plan({(int, int)? due}) => GoalPlan(
      goalOf(
        target: 50000,
        since: (2026, 6),
        due: due,
        puts: [
          (day(2026, 6, 5), 9000),
          (day(2026, 9, 5), 5000),
          (day(2026, 10, 5), 3000),
          (day(2026, 11, 5), 4000),
        ],
      ),
      today,
    );

    test('the last three whole months, not this one nor those before', () {
      expect(plan().pace, (months: 3, perMonth: 4000));
    });

    test('fewer when it is younger, none in its first month', () {
      final young = goalOf(
        target: 50000,
        since: (2026, 11),
        puts: [(day(2026, 11, 5), 700), (day(2026, 12, 5), 900)],
      );
      expect(GoalPlan(young, today).pace, (months: 1, perMonth: 700));
      expect(
        GoalPlan(goalOf(target: 9, since: (2026, 12)), today).pace,
        isNull,
      );
    });

    test('the month it would get there, and how late that is', () {
      // 21,000 held; 29,000 to go at 4,000 a month: eight, this one first.
      expect(plan().estimate, YearMonth(2027, 7));
      expect(plan(due: (2027, 5)).monthsLate, 2);
      expect(plan(due: (2027, 7)).monthsLate, isNull);
      expect(plan().monthsLate, isNull);
    });

    test('none when nothing goes in, more comes out, or it is there', () {
      GoalPlan of(int put, {int target = 5000}) => GoalPlan(
        goalOf(
          target: target,
          opening: 4000,
          since: (2026, 11),
          puts: [if (put != 0) (day(2026, 11, 5), put)],
        ),
        today,
      );
      expect(of(0).estimate, isNull);
      expect(of(-100).estimate, isNull);
      expect(of(1000).estimate, isNull);
      expect(of(1, target: 900000).estimate, isNull);
    });

    test('put in this month more than the pace, it gets there sooner', () {
      final fast = GoalPlan(
        goalOf(
          target: 10000,
          since: (2026, 11),
          puts: [(day(2026, 11, 5), 1000), (day(2026, 12, 5), 7000)],
        ),
        today,
      );
      expect(fast.estimate, YearMonth(2027, 2));
    });
  });

  group('the marks', () {
    test('a quarter each, with the month the plan has it by', () {
      final plan = GoalPlan(
        goalOf(
          target: 80000,
          since: (2026, 9),
          due: (2027, 4),
          puts: [(day(2026, 9, 10), 20000), (day(2026, 12, 10), 1000)],
        ),
        today,
      );
      expect(
        [for (final m in plan.marks) m.level],
        [20000, 40000, 60000, 80000],
      );
      expect(
        [for (final m in plan.marks) m.planned],
        [
          YearMonth(2026, 10),
          YearMonth(2026, 12),
          YearMonth(2027, 2),
          YearMonth(2027, 4),
        ],
      );
      expect(
        [for (final m in plan.marks) m.reached],
        [true, false, false, false],
      );
      expect(plan.marks.first.reachedOn, day(2026, 9, 10));
      // December is not over: its mark is not late yet.
      expect(
        [for (final m in plan.marks) m.late],
        [false, false, false, false],
      );
    });

    test('late once its month is over', () {
      final plan = GoalPlan(
        goalOf(target: 80000, since: (2026, 9), due: (2027, 4)),
        today,
      );
      expect([for (final m in plan.marks) m.late], [true, false, false, false]);
    });

    test('the mark of the month it was set in is late a month on', () {
      final goal = goalOf(target: 80000, since: (2026, 12), due: (2027, 3));
      List<bool> lateOn(DateTime today) => [
        for (final m in GoalPlan(goal, today).marks) m.late,
      ];
      expect(lateOn(day(2027, 1, 1)), [false, false, false, false]);
      expect(lateOn(day(2027, 2, 1)), [true, true, false, false]);
    });

    test('no month planned with none due', () {
      final plan = GoalPlan(goalOf(target: 100), today);
      expect([for (final m in plan.marks) m.planned], [null, null, null, null]);
      expect(plan.marks.any((m) => m.late), isFalse);
    });

    test('a quarter that is no whole dollar is held once it is passed', () {
      // 2.5, 5, 7.5 and 10.
      final marks = GoalPlan(goalOf(target: 10, opening: 2), today).marks;
      expect([for (final m in marks) m.level], [3, 5, 8, 10]);
      expect(marks.first.reached, isFalse);
    });

    test('one held from the start has no day', () {
      final plan = GoalPlan(goalOf(target: 100, opening: 30), today);
      expect(
        (plan.marks.first.reached, plan.marks.first.reachedOn),
        (true, null),
      );
    });
  });

  test('the percent is rounded down: 100 only once it is there', () {
    int of(int saved) =>
        GoalPlan(goalOf(target: 1000, opening: saved), today).percent;
    expect([of(0), of(999), of(1000), of(1500)], [0, 99, 100, 100]);
    expect(GoalPlan(goalOf(target: 1000, opening: 250), today).share, 0.25);
    expect(GoalPlan(goalOf(target: 1000, opening: 2500), today).share, 1);
  });

  test('puts are kept by day, those of a day in the order given', () {
    final goal = goalOf(target: 10).withPuts([
      GoalPut(day(2026, 12, 2), 2),
      GoalPut(day(2026, 12, 1), 1),
      GoalPut(day(2026, 12, 2), 3),
    ]);
    expect([for (final p in goal.puts) p.amount], [1, 2, 3]);
  });
}
