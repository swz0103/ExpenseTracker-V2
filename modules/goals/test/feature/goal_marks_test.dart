import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';
import 'package:ledger_goals/src/feature/goal_marks.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  Future<void> show(WidgetTester tester, Goal goal) {
    final goals = FakeGoals([goal]);
    return onScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: GoalMarks(
          scope: scopeOf(goals),
          plan: GoalPlan(goal, goals.today),
        ),
      ),
    );
  }

  /// The words of the stops, top to bottom.
  List<String> stops(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(find.byType(Text))) text.data!,
  ];

  testWidgets('現在 stands between what is passed and what is ahead, and '
      'the late one is red', (tester) async {
    await show(
      tester,
      goalOf(
        target: 1000,
        since: (2026, 7),
        due: (2026, 12),
        puts: [(day(2026, 8, 3), 300)],
      ),
    );
    expect(stops(tester), [
      '開始',
      '2026/7',
      '25% · 250',
      '2026/8/3 存到',
      '現在 300',
      '30%',
      '50% · 500',
      '晚了，原定 2026/9',
      '75% · 750',
      '計畫 2026/11',
      '100% · 1,000',
      '計畫 2026/12',
    ]);
    final late = tester.widget<Text>(find.textContaining('晚了'));
    expect(late.style!.color, AppColors.negative);
    expect(
      tester.widget<Text>(find.text('計畫 2026/11')).style!.color,
      AppColors.muted,
    );
  });

  testWidgets('there from the start says so; at its target there is no 現在', (
    tester,
  ) async {
    await show(tester, goalOf(target: 1000, opening: 1000));
    expect(find.textContaining('現在'), findsNothing);
    expect(find.text('開始時就有'), findsNWidgets(4));
  });

  testWidgets('with no month due, what is ahead has no month', (tester) async {
    await show(tester, goalOf(target: 1000));
    expect(stops(tester), [
      '開始',
      '2026/1',
      '現在 0',
      '0%',
      '25% · 250',
      '50% · 500',
      '75% · 750',
      '100% · 1,000',
    ]);
  });

  testWidgets('the line is painted again only when its colours change', (
    tester,
  ) async {
    await show(tester, goalOf(target: 1000, due: (2026, 12)));
    final lines = [
      // Every other painter is the tick's own.
      for (final paint in tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(GoalMarks),
          matching: find.byType(CustomPaint),
        ),
      ))
        if (paint.painter case final painter? when painter is! GlyphPainter)
          painter,
    ];
    expect(lines, hasLength(6));
    expect(lines[1].shouldRepaint(lines[1]), isFalse);
    expect(lines[0].shouldRepaint(lines[2]), isTrue);
  });
}
