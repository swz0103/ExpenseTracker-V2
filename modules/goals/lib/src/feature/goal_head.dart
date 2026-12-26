import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/goal_plan.dart';
import '../model/words.dart';
import 'goal_look.dart';
import 'goal_row.dart';
import 'goals_looks.dart';

/// The top of a goal's page, on its own tint: its month and how it
/// stands, how much it holds of its target, and what is left, what it
/// takes a month and what was put in lately, side by side.
class GoalHead extends StatelessWidget {
  const GoalHead({super.key, required this.scope, required this.plan});

  final GoalsScope scope;
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final goal = plan.goal;
    final color = GoalsScope.colorOf(goal);
    final stands = _stands(color);
    return ColorCard(
      color: color,
      // The figures at its foot bring room of their own.
      padding: EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        goal.closed ? Space.s4 : Space.s1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SquareIcon(
                scope.looks.glyphOf(goal.icon),
                color,
                size: IconTile.large,
              ),
              const SizedBox(width: Space.s3),
              // With large words the two are under each other.
              if (largeText(context))
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      KeepFigures(child: _when()),
                      stands,
                    ],
                  ),
                )
              else ...[
                Expanded(child: KeepFigures(child: _when())),
                const SizedBox(width: Space.s2),
                stands,
              ],
            ],
          ),
          const SizedBox(height: Space.s1),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: GoalSaved(
                  scope: scope,
                  plan: plan,
                  size: TextSize.figure,
                ),
              ),
              const SizedBox(width: Space.s2),
              Text(
                GoalWords.percent(plan.percent),
                style: TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                  color: deepOf(color),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s2),
          GoalBar(share: plan.share, color: color),
          if (!goal.closed) FigureColumns(_figures(), inCard: true),
        ],
      ),
    );
  }

  /// Whether it keeps up with its month: 落後 1,200.
  Widget _stands(Color color) {
    final standing = plan.standing;
    return Pill(
      switch (standing) {
        GoalBehind(:final by) => GoalWords.behindBy(
          standingWord(standing),
          scope.money(by),
        ),
        _ => standingWord(standing),
      },
      color: standingColor(standing, color),
      tinted: true,
    );
  }

  /// 2027/5 底前, or what there is to say of its month. How many months
  /// that is, the list of goals says.
  Widget _when() {
    final (words, spoken) = switch ((plan.standing, plan.due)) {
      (GoalClosed(:final on), _) => (GoalWords.endedIn(formatYMMM(on)), null),
      (GoalReached(:final on?), _) => (
        GoalWords.reachedIn(formatYMMM(on)),
        null,
      ),
      (_, final due?) when plan.monthsLeft != 0 => (
        GoalWords.dueShort(formatYM(due.asUtcMidnight)),
        GoalWords.dueBy(formatYMMM(due.asUtcMidnight)),
      ),
      _ => (dueWords(plan), null),
    };
    return Text(words, semanticsLabel: spoken, style: mutedSmall);
  }

  List<FigureColumn> _figures() {
    FigureColumn figure(String label, int value) => FigureColumn(
      label: label,
      value: scope.money(value),
      spoken: scope.spoken(value),
    );
    return [
      figure(GoalWords.left, plan.left),
      if (plan.monthly case final monthly?)
        figure(GoalWords.monthly, monthly)
      else
        figure(GoalWords.thisMonth, plan.putThisMonth),
      if (plan.pace case final pace?)
        figure(GoalWords.averageHead, pace.perMonth),
    ];
  }
}
