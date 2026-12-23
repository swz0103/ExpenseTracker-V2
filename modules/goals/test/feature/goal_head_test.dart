import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';
import 'package:ledger_goals/src/feature/goal_head.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  Future<void> show(WidgetTester tester, Goal goal) {
    final goals = FakeGoals([goal]);
    return onScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: GoalHead(
          scope: scopeOf(goals),
          plan: GoalPlan(goal, goals.today),
        ),
      ),
    );
  }

  testWidgets('its month, how it stands, and three figures side by side', (
    tester,
  ) async {
    await show(
      tester,
      goalOf(
        target: 12000,
        since: (2026, 8),
        due: (2027, 1),
        puts: [(day(2026, 8, 31), 2000), (day(2026, 9, 30), 1000)],
      ),
    );
    expect(find.text('2027/1 底前'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('2027 年 1 月底前')), findsOneWidget);
    expect(find.text('落後 1,000'), findsOneWidget);
    final tops = {
      for (final label in ['還差', '每月要', '最近平均'])
        tester.getTopLeft(find.text(label)).dy,
    };
    expect(tops, hasLength(1));
    for (final figure in ['9,000', '2,250', '1,500']) {
      expect(find.text(figure), findsOneWidget);
    }
  });

  testWidgets('with no month due, what this month put in; no average before '
      'a month is over', (tester) async {
    await show(
      tester,
      goalOf(target: 900, since: (2026, 10), puts: [(day(2026, 10, 2), 300)]),
    );
    expect(find.text('本月已存'), findsOneWidget);
    expect(find.text('最近平均'), findsNothing);
    expect(find.textContaining('落後'), findsNothing);
    expect(find.text('不設期限'), findsNWidgets(2));
  });

  testWidgets('ended, only when and what it held', (tester) async {
    await show(
      tester,
      goalOf(target: 900, opening: 900).closedAt(day(2026, 9, 1)),
    );
    expect(find.text('2026 年 9 月結束'), findsOneWidget);
    expect(find.text('還差'), findsNothing);
  });

  testWidgets('come to, the month it was; its month over, the one it had', (
    tester,
  ) async {
    await show(tester, goalOf(target: 900, puts: [(day(2026, 9, 1), 900)]));
    expect(find.text('2026 年 9 月存到'), findsOneWidget);
    await show(tester, goalOf(target: 900, due: (2026, 8)));
    expect(find.text('原定 2026 年 8 月'), findsOneWidget);
  });
}
