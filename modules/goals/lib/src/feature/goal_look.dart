import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:flutter/material.dart';

import '../calc/goal_plan.dart';

/// The one word for where a goal stands.
String standingWord(GoalStanding standing) => switch (standing) {
  GoalClosed() => StatusWords.ended,
  GoalReached() => StatusWords.reached,
  GoalOpenEnded() => StatusWords.openEnded,
  GoalOverdue() => StatusWords.pastDue,
  GoalOnTrack() => StatusWords.onTrack,
  GoalBehind() => StatusWords.behind,
};

/// The colour of [standingWord]: red for one that needs looking at, the
/// goal's own ([color]) for the rest.
Color standingColor(GoalStanding standing, Color color) => switch (standing) {
  GoalOverdue() || GoalBehind() => AppColors.negative,
  GoalClosed() => AppColors.muted,
  _ => color,
};

/// How far a goal is, or a month's share is put in: [share], 0 to 1, of
/// a bar in [color]. Said in words beside it, so a screen reader passes
/// it by.
class GoalBar extends StatelessWidget {
  const GoalBar({super.key, required this.share, required this.color});

  final double share;
  final Color color;

  static const _height = 8.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(Radii.extraSmall),
      child: SizedBox(
        height: _height,
        child: ColoredBox(
          color: trackOf(color, 0.3),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: share,
            child: ColoredBox(color: markOf(color)),
          ),
        ),
      ),
    ),
  );
}
