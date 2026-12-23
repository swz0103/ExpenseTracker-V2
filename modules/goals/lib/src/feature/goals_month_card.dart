import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/goals_month.dart';
import '../model/words.dart';
import 'goal_look.dart';
import 'goals_looks.dart';

/// The top of 存錢目標: what this month asks for in all, how much of it
/// is put in, and 一次撥入 for the rest; what the goals hold when this
/// month asks for nothing. Goals that hold more than the accounts do are
/// told: some of it must be spent.
class GoalsMonthCard extends StatelessWidget {
  const GoalsMonthCard({
    super.key,
    required this.scope,
    required this.goals,
    required this.onPutAll,
  });

  final GoalsScope scope;
  final GoalsMonth goals;

  /// Puts every goal's share still to go in.
  final VoidCallback onPutAll;

  int get _month => scope.book.today.month;

  /// Whether this month asks for anything.
  bool get _asks => goals.need > 0;

  /// What was put in past what the month asked for, or with nothing
  /// asked, all put in.
  String get _besides {
    final extra = scope.money(goals.extra);
    return _asks
        ? GoalWords.putBesides(extra)
        : GoalWords.putThisMonth(_month, extra);
  }

  @override
  Widget build(BuildContext context) {
    final over = goals.held - scope.held;
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _figure()),
              if (goals.left > 0) ...[
                const SizedBox(width: Space.s2),
                _putAll(),
              ] else if (_asks)
                const Pill(GoalWords.monthDone, tinted: true),
            ],
          ),
          // Nothing put in yet: what is left is the figure over it, and the
          // bar has nothing to show.
          if (_asks && goals.put > 0) ...[
            const SizedBox(height: Space.s2),
            GoalBar(share: goals.share, color: AppColors.accent),
            const SizedBox(height: Space.s2),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Space.s3,
              children: [
                Text(
                  GoalWords.putSoFar(scope.money(goals.put)),
                  style: mutedSmall,
                ),
                if (goals.left > 0)
                  Text(
                    GoalWords.stillToPut(scope.money(goals.left)),
                    style: mutedSmall,
                  ),
              ],
            ),
          ],
          if (goals.extra > 0)
            KeepFigures(child: Text(_besides, style: mutedSmall)),
          if (_asks)
            KeepFigures(
              child: Text(
                GoalWords.heldIs(scope.money(goals.held)),
                style: mutedSmall,
              ),
            ),
          if (goals.held > 0 && over > 0)
            KeepFigures(
              child: Text(
                GoalWords.overHeld(scope.money(over)),
                style: const TextStyle(
                  fontSize: TextSize.small,
                  color: AppColors.negative,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// What the month asks for in all, or with none what the goals hold.
  Widget _figure() {
    final figure = _asks ? goals.need : goals.held;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _asks ? GoalWords.monthNeeds(_month) : GoalWords.heldInAll,
            style: accentLabel,
          ),
          OneLine(
            scope.money(figure),
            semanticsLabel: scope.spoken(figure),
            style: const TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _putAll() => FilledButton(
    onPressed: onPutAll,
    style: solidButton(
      AppColors.accent,
      minimumSize: const Size(0, Controls.button),
      radius: Radii.large,
      padding: const EdgeInsets.symmetric(horizontal: Space.s4),
    ),
    child: const Text(
      GoalWords.putAll,
      style: TextStyle(fontWeight: FontWeight.w800),
    ),
  );
}
