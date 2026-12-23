import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart' show BookTopic;

import '../calc/goals_month.dart';
import '../model/words.dart';
import 'goal_editor.dart';
import 'goal_row.dart';
import 'goals_looks.dart';
import 'goals_month_card.dart';

/// 存錢目標: what this month asks for in all, then the goals down one line
/// from today, the one due first at the top, and those come to or ended
/// at the foot.
class GoalsPage extends StatelessWidget {
  const GoalsPage({super.key, required this.scope});

  final GoalsScope scope;

  Future<void> _add(BuildContext context) async {
    final id = await editGoal(context, scope);
    if (id != null) scope.nav.open(GoalsPages.goal, id: id);
  }

  /// Puts what this month still asks for into every goal, told as one
  /// change with one 復原.
  void _putAll(BuildContext context, GoalsMonth goals) {
    final shares = goals.shares;
    scope.tell(
      context,
      GoalWords.didPutAll(shares.length, scope.money(goals.left)),
      () {
        final undos = [
          for (final (plan, amount) in shares)
            // Exception to undo rule: told as one, just above.
            ?scope.book.put(plan.goal.id, amount),
        ];
        return () {
          for (final undo in undos.reversed) {
            undo();
          }
        };
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The goals, and what the accounts hold, which they are a share of.
    listenable: scope.page.book.watch(const {
      BookTopic.goals,
      BookTopic.entries,
      BookTopic.accounts,
      BookTopic.market,
    }),
    builder: (context, _) {
      final goals = GoalsMonth(scope.book.goals, scope.book.today);
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
        header: CenterHeader(
          GoalWords.title,
          onBack: scope.nav.back,
          actions: [
            HeaderButton(
              glyph: Glyph.add,
              label: GoalWords.add,
              onTap: () => _add(context),
            ),
          ],
        ),
        children: goals.isEmpty
            ? [
                EmptyState(
                  glyph: Glyph.target,
                  color: ToolColors.goals,
                  message: GoalWords.none,
                  action: GoalWords.add,
                  onAction: () => _add(context),
                ),
              ]
            : [
                GoalsMonthCard(
                  scope: scope,
                  goals: goals,
                  onPutAll: () => _putAll(context, goals),
                ),
                if (goals.running.isNotEmpty) ...[
                  const SizedBox(height: Space.s2),
                  TimelinePoint(
                    GoalWords.todayIs(formatMd(scope.book.today)),
                    below: true,
                  ),
                ],
                for (final (i, plan) in goals.running.indexed)
                  GoalRow(
                    scope: scope,
                    plan: plan,
                    last: i == goals.running.length - 1,
                  ),
                if (goals.finished.isNotEmpty)
                  const SectionTitle(GoalWords.finished),
                for (final plan in goals.finished)
                  FinishedGoalRow(scope: scope, plan: plan),
                const SizedBox(height: Space.s4),
                const Text(
                  GoalWords.apart,
                  textAlign: TextAlign.center,
                  style: mutedCaption,
                ),
              ],
      );
    },
  );
}
