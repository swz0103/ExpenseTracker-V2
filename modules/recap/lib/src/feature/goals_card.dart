import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/recap.dart';
import '../model/recap_reads.dart';
import '../model/words.dart';
import 'goal_route.dart';
import 'recap_looks.dart';
import 'story_card.dart';

/// 存錢目標: the first goal as a way flown from its start to its target,
/// how long the rest takes at the month's pace and what it needs to be in
/// time; the others as small cards with a bar.
class GoalsCard extends StatelessWidget {
  const GoalsCard({
    super.key,
    required this.scope,
    required this.month,
    required this.story,
  });

  final RecapScope scope;
  final YearMonth month;
  final GoalsStory story;

  @override
  Widget build(BuildContext context) {
    final goal = story.main;
    final color = shownColor(Color(goal.color));
    return StoryCard(
      month: month,
      title: RecapWords.goals,
      color: color,
      head: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(goal.name, style: _said),
              StoryFigure(
                goal.left == 0
                    ? RecapWords.goalDone
                    : RecapWords.goalAt(goal.percent),
              ),
              KeepFigures(
                child: Text(
                  RecapWords.savedOf(
                    scope.money(goal.saved),
                    scope.money(goal.target),
                  ),
                  semanticsLabel: RecapWords.spokenSaved(
                    scope.spoken(goal.saved),
                    scope.spoken(goal.target),
                  ),
                  style: mutedSmall,
                ),
              ),
            ],
          ),
        ),
      ],
      children: [
        GroupBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GoalRoute(
                share: goal.target <= 0 ? 0 : goal.saved / goal.target,
                color: color,
                glyph: scope.looks.glyphOf(goal.icon),
              ),
              const SizedBox(height: Space.s2),
              for (final said in _about(goal))
                Padding(
                  padding: const EdgeInsets.only(top: Space.half),
                  child: KeepFigures(
                    child: Text(
                      said,
                      style: const TextStyle(fontSize: TextSize.body),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (story.others.isNotEmpty) ...[
          const StoryLabel(RecapWords.others),
          Sections([
            for (final other in story.others.take(_othersShown))
              _Other(scope: scope, goal: other),
          ], gap: Space.s2),
        ],
      ],
    );
  }

  static const _othersShown = 3;
  static const _said = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w700,
  );

  /// What was put in over the month, how long the rest takes at that, and
  /// what each month needs to be in time.
  List<String> _about(RecapGoal goal) => [
    switch (goal.put) {
      0 => RecapWords.goalNoPut(month.month),
      > 0 => RecapWords.goalPut(month.month, scope.money(goal.put)),
      _ => RecapWords.goalTaken(month.month, scope.money(-goal.put)),
    },
    if (goal.monthsMore case final months?) RecapWords.monthsMore(months),
    if (goal.late)
      RecapWords.goalLate
    else if (goal.monthly case final monthly? when monthly > 0)
      RecapWords.monthly(scope.money(monthly)),
  ];
}

/// Another goal: its name, how far it is, and a bar of that.
class _Other extends StatelessWidget {
  const _Other({required this.scope, required this.goal});

  final RecapScope scope;
  final RecapGoal goal;

  static const _bar = 6.0;

  @override
  Widget build(BuildContext context) {
    final color = shownColor(Color(goal.color));
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(Space.s3),
        decoration: BoxDecoration(
          color: tintOf(color),
          borderRadius: BorderRadius.circular(Radii.large),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: OneLine(
                    goal.name,
                    style: const TextStyle(
                      fontSize: TextSize.small,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: Space.s2),
                Text(
                  goal.left == 0
                      ? RecapWords.goalDone
                      : RecapWords.goalAt(goal.percent),
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: deepOf(color),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.s2),
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.extraSmall),
              child: SizedBox(
                height: _bar,
                child: ColoredBox(
                  color: trackOf(color, 0.3),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: goal.percent / 100,
                    child: ColoredBox(color: markOf(color)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
