import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/goal_plan.dart';
import '../model/words.dart';
import 'goal_look.dart';
import 'goals_looks.dart';

/// 已完成, at the foot of 存錢目標: what those come to or ended hold in all
/// beside the title, then a card each, two to a row; one to a row when a
/// figure does not fit half of it.
class FinishedGoals extends StatelessWidget {
  const FinishedGoals({super.key, required this.scope, required this.plans});

  final GoalsScope scope;
  final List<GoalPlan> plans;

  @override
  Widget build(BuildContext context) {
    final all = plans.fold(0, (sum, plan) => sum + plan.saved);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          GoalWords.finished,
          trailing: Text(
            GoalWords.finishedSum(scope.money(all)),
            semanticsLabel: GoalWords.finishedSum(scope.spoken(all)),
            style: mutedSmall,
          ),
        ),
        CardGrid(
          gap: Space.s2,
          fit: FigureFit(
            [for (final plan in plans) scope.money(plan.saved)],
            _amount,
            across: Space.s3 * 2 + _tick + Space.s1,
          ),
          [
            for (final plan in plans)
              FinishedGoalCard(scope: scope, plan: plan),
          ],
        ),
      ],
    );
  }

  static const _amount = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
  );
  static const _tick = 17.0;
}

/// A goal come to or ended: its icon and name, what it holds, and when it
/// was with how long it took. The card is grey and the mark and the check
/// are gold, whatever the goal's own colour, so it keeps out of the way of
/// those still saved for; one ended short of its target has no check.
class FinishedGoalCard extends StatelessWidget {
  const FinishedGoalCard({super.key, required this.scope, required this.plan});

  final GoalsScope scope;
  final GoalPlan plan;

  static const _mark = 30.0;

  @override
  Widget build(BuildContext context) {
    final goal = plan.goal;
    final came = plan.left == 0;
    final tone = came ? Palette.gold : AppColors.faint;
    void open() => scope.nav.open(GoalsPages.goal, id: goal.id);
    final when = _when();
    return ReadAsButton(
      label: '${goal.name} ${scope.spoken(plan.saved)} $when',
      onTap: open,
      child: GroupBox(
        padding: const EdgeInsets.all(Space.s3),
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                RoundIcon(
                  scope.looks.glyphOf(goal.icon),
                  tone,
                  size: _mark,
                  filled: true,
                ),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: Text(
                    goal.name,
                    style: const TextStyle(
                      fontSize: TextSize.small,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.s2),
            Row(
              children: [
                Expanded(
                  child: OneLine(
                    scope.money(plan.saved),
                    style: FinishedGoals._amount,
                  ),
                ),
                if (came) ...[
                  const SizedBox(width: Space.s1),
                  GlyphIcon(
                    Glyph.check,
                    size: FinishedGoals._tick,
                    color: deepOf(tone),
                  ),
                ],
              ],
            ),
            Text(when, style: mutedCaption),
          ],
        ),
      ),
    );
  }

  /// 9 月存到 · 花 3 個月, with the year of one before this; 9 月結束 for one
  /// ended short of its target.
  String _when() {
    final came = plan.reachedOn;
    if (came != null) {
      final month = YearMonth.of(came);
      return [
        GoalWords.reachedIn(_month(month)),
        GoalWords.took(plan.since.monthsUntil(month) + 1),
      ].join(GoalWords.separator);
    }
    return switch (plan.standing) {
      GoalClosed(:final on) => GoalWords.endedIn(_month(YearMonth.of(on))),
      final standing => standingWord(standing),
    };
  }

  /// The month, with its year when that is not this one.
  String _month(YearMonth month) =>
      monthWord(month.year, month.month, today: scope.book.today);
}
