import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';
import 'package:ledger_goals/src/feature/goal_look.dart';

import '../support/fake_goals.dart';

void main() {
  test('one word for each standing; red only for what needs looking at', () {
    final day = DateTime.utc(2026, 10, 4);
    const own = Color(0xFF4F7CAC);
    final standings = <GoalStanding, (String, Color)>{
      const GoalOnTrack(): ('跟得上', own),
      const GoalOpenEnded(): ('不設期限', own),
      GoalReached(day): ('已存到', own),
      const GoalBehind(300): ('落後', AppColors.negative),
      const GoalOverdue(300): ('過了期限', AppColors.negative),
      GoalClosed(day): ('已結束', AppColors.muted),
    };
    for (final MapEntry(:key, :value) in standings.entries) {
      expect((standingWord(key), standingColor(key, own)), value);
    }
  });

  testWidgets('the bar is filled as far as its share', (tester) async {
    await onScreen(
      tester,
      const Center(
        child: SizedBox(
          width: 200,
          child: GoalBar(share: 0.25, color: AppColors.accent),
        ),
      ),
    );
    final filled = find.descendant(
      of: find.byType(FractionallySizedBox),
      matching: find.byType(ColoredBox),
    );
    expect(tester.getSize(filled).width, 50);
    expect(tester.widget<ColoredBox>(filled).color, markOf(AppColors.accent));
  });
}
