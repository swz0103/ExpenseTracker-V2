import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/goal_plan.dart';
import '../model/words.dart';
import 'goal_look.dart';
import 'goals_looks.dart';

/// 還有 5 個月, 這個月到期, 原定 2026 年 8 月 once its month is over, or
/// 不設期限: a goal's month in a few words.
String dueWords(GoalPlan plan) => switch ((plan.due, plan.monthsLeft)) {
  (final due?, 0) => GoalWords.wasDue(' ${formatYMMM(due.asUtcMidnight)}'),
  (_, final months?) => GoalWords.monthsLeft(months),
  _ => GoalWords.openEnded,
};

/// How much a goal holds of its target: 86,000 / 120,000, the first in
/// [size].
class GoalSaved extends StatelessWidget {
  const GoalSaved({
    super.key,
    required this.scope,
    required this.plan,
    this.size = TextSize.title,
  });

  final GoalsScope scope;
  final GoalPlan plan;
  final double size;

  @override
  Widget build(BuildContext context) => KeepFigures(
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: scope.money(plan.saved),
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w800),
          ),
          TextSpan(
            text: GoalWords.ofTarget(scope.money(plan.target)),
            style: mutedSmall,
          ),
        ],
      ),
      semanticsLabel: GoalWords.spokenSaved(
        scope.spoken(plan.saved),
        scope.spoken(plan.target),
      ),
    ),
  );
}

/// A goal still saved for, on the line of 存錢目標: its icon, then a card
/// in its own colour with how far it is and what it takes a month; how it
/// stands only when that needs looking at (落後, 已過期).
class GoalRow extends StatelessWidget {
  const GoalRow({
    super.key,
    required this.scope,
    required this.plan,
    required this.first,
    required this.last,
  });

  final GoalsScope scope;
  final GoalPlan plan;

  /// Nothing over it on the line, and nothing under it.
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final goal = plan.goal;
    final color = GoalsScope.colorOf(goal);
    final standing = plan.standing;
    return TimelineRecord.custom(
      color: color,
      leading: RoundIcon(
        scope.looks.glyphOf(goal.icon),
        color,
        size: IconTile.small,
      ),
      above: !first,
      below: !last,
      onTap: () => scope.nav.open(GoalsPages.goal, id: goal.id),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.name,
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (standing is GoalBehind || standing is GoalOverdue) ...[
                const SizedBox(width: Space.s2),
                Pill(
                  standingWord(standing),
                  color: standingColor(standing, color),
                  tinted: true,
                ),
              ],
            ],
          ),
          const SizedBox(height: Space.s1),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: GoalSaved(scope: scope, plan: plan),
              ),
              const SizedBox(width: Space.s2),
              Text(
                GoalWords.percent(plan.percent),
                style: TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w800,
                  color: deepOf(color),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s1),
          GoalBar(share: plan.share, color: color),
          const SizedBox(height: Space.s1),
          KeepFigures(child: Text(_under(), style: mutedSmall)),
        ],
      ),
    );
  }

  /// 還有 5 個月 · 每月要 6,800: two facts at most, the rest is on the
  /// goal's page.
  String _under() => [
    dueWords(plan),
    if (plan.monthly case final monthly? when monthly > 0)
      GoalWords.needsMonthly(scope.money(monthly)),
  ].join(GoalWords.separator);
}

/// A goal come to or ended, at the foot of 存錢目標: when, and how much it
/// holds.
class FinishedGoalRow extends StatelessWidget {
  const FinishedGoalRow({super.key, required this.scope, required this.plan});

  final GoalsScope scope;
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final goal = plan.goal;
    return TimelineRecord(
      glyph: scope.looks.glyphOf(goal.icon),
      color: plan.goal.closed ? AppColors.faint : GoalsScope.colorOf(goal),
      title: goal.name,
      detail: switch (plan.standing) {
        GoalClosed(:final on) => GoalWords.endedIn(formatYMMM(on)),
        GoalReached(:final on?) => GoalWords.reachedIn(formatYMMM(on)),
        final standing => standingWord(standing),
      },
      amount: OneLine(
        scope.money(plan.saved),
        semanticsLabel: scope.spoken(plan.saved),
        style: const TextStyle(
          fontSize: TextSize.body,
          fontWeight: FontWeight.w800,
        ),
      ),
      onTap: () => scope.nav.open(GoalsPages.goal, id: goal.id),
    );
  }
}
