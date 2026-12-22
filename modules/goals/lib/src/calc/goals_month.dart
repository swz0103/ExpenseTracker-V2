import 'package:ledger_entries/model/goal.dart';

import 'goal_plan.dart';

/// Every goal as of today, in the order 存錢目標 shows them, and what this
/// month asks for in all.
final class GoalsMonth {
  GoalsMonth(Iterable<Goal> goals, DateTime today)
    : this._([for (final goal in goals) GoalPlan(goal, today)]);

  GoalsMonth._(List<GoalPlan> plans)
    : running = _byDue([
        for (final plan in plans)
          if (!_over(plan)) plan,
      ]),
      finished = _latestFirst([
        for (final plan in plans)
          if (_over(plan)) plan,
      ]);

  /// Those still saved for: the one due first at the top, those with no
  /// month in mind last.
  final List<GoalPlan> running;

  /// Those that came to their target and those ended, the latest first.
  final List<GoalPlan> finished;

  bool get isEmpty => running.isEmpty && finished.isEmpty;

  /// The goal the others stand behind: the first of [running].
  GoalPlan? get main => running.firstOrNull;

  /// What this month asks for: each goal's share, those with a month due.
  late final int need = _plans.fold(0, (sum, p) => sum + (p.monthly ?? 0));

  /// What is still to put in of [need], goal by goal: more put into one
  /// makes up for no other.
  late final int left = _plans.fold(0, (sum, p) => sum + p.leftThisMonth);

  /// What was put in of [need].
  int get put => need - left;

  /// What was put in past what this month asked for: into a goal that had
  /// its share, or one that asks for none.
  late final int extra = _plans.fold(0, (sum, p) {
    final over = p.putThisMonth - (p.monthly ?? 0);
    return over > 0 ? sum + over : sum;
  });

  /// How much of [need] is put in, 0 to 1; whole when nothing is asked.
  double get share => need == 0 ? 1 : put / need;

  /// All held by the goals not ended: the money told apart for them.
  late final int held = _plans.fold(0, (sum, p) => sum + p.saved);

  /// The goals this month still asks for, with how much each.
  List<(GoalPlan, int)> get shares => [
    for (final plan in _plans)
      if (plan.leftThisMonth > 0) (plan, plan.leftThisMonth),
  ];

  /// Every goal not ended, those that came to their target too.
  late final List<GoalPlan> _plans = [
    for (final plan in [...running, ...finished])
      if (!plan.goal.closed) plan,
  ];

  static bool _over(GoalPlan plan) => plan.goal.closed || plan.left == 0;

  static List<GoalPlan> _byDue(List<GoalPlan> plans) {
    final placed = [for (final (i, p) in plans.indexed) (i, p)]
      ..sort((a, b) {
        final (x, y) = (a.$2.goal.due, b.$2.goal.due);
        final byDue = switch ((x, y)) {
          (null, null) => 0,
          (null, _) => 1,
          (_, null) => -1,
          (final x?, final y?) => x.compareTo(y),
        };
        return byDue != 0 ? byDue : a.$1 - b.$1;
      });
    return List.unmodifiable([for (final (_, p) in placed) p]);
  }

  static List<GoalPlan> _latestFirst(List<GoalPlan> plans) {
    DateTime dayOf(GoalPlan plan) => switch (plan.standing) {
      GoalClosed(:final on) => on,
      GoalReached(on: final on?) => on,
      _ => plan.goal.since,
    };
    final placed = [for (final (i, p) in plans.indexed) (i, p)]
      ..sort((a, b) {
        final byDay = dayOf(b.$2).compareTo(dayOf(a.$2));
        return byDay != 0 ? byDay : a.$1 - b.$1;
      });
    return List.unmodifiable([for (final (_, p) in placed) p]);
  }
}
