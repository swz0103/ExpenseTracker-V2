import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/done_messages.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:shell/book.dart' show BookTopic;

import '../calc/goal_plan.dart';
import '../model/words.dart';
import 'goal_editor.dart';
import 'goal_head.dart';
import 'goal_marks.dart';
import 'goal_puts.dart';
import 'goals_looks.dart';

/// A goal's page: how it stands, its way to the target with 現在 on it,
/// putting money in, and what was put in and taken out.
class GoalPage extends StatelessWidget {
  const GoalPage({super.key, required this.scope, required this.id});

  final GoalsScope scope;
  final String id;

  void _setClosed(BuildContext context, Goal goal, {required bool closed}) =>
      scope.tell(
        context,
        closed ? GoalWords.didEnd(goal.name) : GoalWords.didRunAgain(goal.name),
        // Exception to undo rule: told by [GoalsScope.tell].
        () => scope.book.setClosed(id, closed: closed),
      );

  void _delete(BuildContext context, Goal goal) {
    final gone = scope.tell(
      context,
      DoneWords.deleted(goal.name),
      // Exception to undo rule: told by [GoalsScope.tell].
      () => scope.book.removeGoal(id),
    );
    if (gone) scope.nav.back();
  }

  Widget _menu(BuildContext context, Goal goal) => DotsMenu(bare: true, [
    DotsItem(
      Glyph.edit,
      Words.edit,
      () => editGoal(context, scope, goal: goal),
    ),
    goal.closed
        ? DotsItem(
            Glyph.reset,
            GoalWords.runAgain,
            () => _setClosed(context, goal, closed: false),
          )
        : DotsItem(
            Glyph.flag,
            GoalWords.end,
            () => _setClosed(context, goal, closed: true),
          ),
    DotsItem(
      Glyph.trash,
      Words.delete,
      () => _delete(context, goal),
      danger: true,
    ),
  ]);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scope.page.book.watch(const {BookTopic.goals}),
    builder: (context, _) {
      final goal = scope.book.goal(id);
      // Taken away, or put back by its 復原 after the page was left.
      if (goal == null) {
        return HeadedList(
          header: CenterHeader(GoalWords.title, onBack: scope.nav.back),
          children: const [
            EmptyState(
              glyph: Glyph.target,
              color: ToolColors.goals,
              message: GoalWords.gone,
            ),
          ],
        );
      }
      final plan = GoalPlan(goal, scope.book.today);
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
        header: CenterHeader(
          goal.name,
          onBack: scope.nav.back,
          actions: [_menu(context, goal)],
        ),
        children: [
          GoalHead(scope: scope, plan: plan),
          const SectionTitle(GoalWords.marks),
          GoalMarks(scope: scope, plan: plan),
          for (final line in outlookOf(scope, plan))
            Padding(
              padding: const EdgeInsets.only(top: Space.s1),
              child: KeepFigures(child: Text(line, style: mutedSmall)),
            ),
          if (!goal.closed) ...[
            const SizedBox(height: Space.s4),
            GoalPutCard(
              scope: scope,
              plan: plan,
              onEnd: () => _setClosed(context, goal, closed: true),
            ),
          ],
          GoalHistory(scope: scope, goal: goal),
        ],
      );
    },
  );
}

/// What can be said ahead of a goal still saved for: when it would be
/// there at its own pace, and what a month takes to be in time when that
/// is late or cannot be said.
List<String> outlookOf(GoalsScope scope, GoalPlan plan) {
  if (plan.goal.closed || plan.left == 0) return const [];
  final inTime = plan.estimate != null && plan.monthsLate == null;
  return [
    if (plan.estimate case final month?)
      GoalWords.estimate(
        ' ${formatYMMM(month.asUtcMidnight)}',
        plan.monthsLate ?? 0,
      )
    else if (plan.pace case final pace? when pace.perMonth <= 0)
      GoalWords.noPace(pace.months),
    if (plan.monthly case final monthly? when monthly > 0 && !inTime)
      GoalWords.toKeepUp(scope.money(monthly)),
  ];
}
