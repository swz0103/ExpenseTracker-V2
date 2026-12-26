import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';
import 'package:ledger_goals/src/feature/goal_row.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  late FakeGoals goals;
  Future<void> show(WidgetTester tester, Goal goal) async {
    goals = FakeGoals([goal]);
    final scope = scopeOf(goals);
    final plan = GoalPlan(goal, goals.today);
    await onScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: GoalRow(scope: scope, plan: plan, first: true, last: true),
      ),
    );
  }

  testWidgets('a goal says how it stands, how far it is and what it takes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      goalOf(
        target: 12000,
        since: (2026, 8),
        due: (2027, 1),
        puts: [(day(2026, 8, 31), 2000), (day(2026, 9, 30), 1000)],
      ),
    );
    expect(pills(tester), ['落後']);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('還有 4 個月 · 每月要 2,250'), findsOneWidget);
    // One node, read as one: the name, how it stands and both amounts.
    expect(
      find.bySemanticsLabel(
        RegExp('日本旅行[\\s\\S]*落後[\\s\\S]*已存 3,000 元，目標 12,000 元'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('日本旅行'));
    expect(goals.asked, ['open goals.goal goal']);
    semantics.dispose();
  });

  testWidgets('with no month due, or one that is over, it says so', (
    tester,
  ) async {
    await show(tester, goalOf(target: 9000, since: (2026, 10)));
    expect(find.text('不設期限'), findsOneWidget);
    expect(pills(tester), isEmpty);
    await show(tester, goalOf(target: 9000, since: (2026, 5), due: (2026, 8)));
    expect(pills(tester), ['過了期限']);
    expect(find.textContaining('原定 2026 年 8 月'), findsOneWidget);
  });
}
