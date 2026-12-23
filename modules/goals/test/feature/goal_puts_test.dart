import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';
import 'package:ledger_goals/src/feature/goal_puts.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  late FakeGoals goals;
  var ended = 0;
  Future<void> show(WidgetTester tester, Goal goal) {
    goals = FakeGoals([goal]);
    ended = 0;
    final scope = scopeOf(goals);
    return onScreen(
      tester,
      ListenableBuilder(
        listenable: goals,
        builder: (context, _) => Column(
          children: [
            GoalPutCard(
              scope: scope,
              plan: GoalPlan(goals.goals.single, goals.today),
              onEnd: () => ended++,
            ),
            GoalHistory(scope: scope, goal: goals.goals.single),
          ],
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, String words) async {
    await tester.tap(find.text(words));
    await tester.pumpAndSettle();
  }

  final due = goalOf(target: 3000, since: (2026, 10), due: (2026, 12));

  testWidgets('撥入 puts in what the month still needs, taken back by 復原', (
    tester,
  ) async {
    await show(tester, due);
    expect(find.text('10 月還要撥 1,000'), findsOneWidget);
    expect(find.text('拿出來'), findsNothing);
    await tap(tester, '撥入');
    expect(goals.goals.single.saved, 1000);
    expect(find.text('已撥 1,000 到「日本旅行」'), findsOneWidget);
    expect(find.text('10 月存夠了'), findsOneWidget);
    expect(find.text('10 月存了 1,000'), findsOneWidget);
    await undo(tester);
    expect(goals.goals.single.saved, 0);
  });

  testWidgets('another amount is typed; none, or a closed calculator, puts '
      'in nothing', (tester) async {
    await show(tester, due);
    for (final nothing in [null, 0]) {
      goals.typed = nothing;
      await tap(tester, '改金額');
      expect(goals.goals.single.puts, isEmpty);
    }
    goals.typed = 250;
    await tap(tester, '改金額');
    expect(goals.asked.last, 'type 撥入「日本旅行」 0');
    expect(goals.goals.single.saved, 250);
    expect(find.text('10 月還要撥 750'), findsOneWidget);
  });

  testWidgets('money is taken out, never more than is there', (tester) async {
    await show(tester, goalOf(target: 3000, opening: 800));
    expect(find.text('想存多少都可以'), findsOneWidget);
    goals.typed = 900;
    await tap(tester, '拿出來');
    expect(goals.asked, ['type 從「日本旅行」拿出來 0', 'refused']);
    expect(goals.goals.single.saved, 800);
    goals.typed = 300;
    await tap(tester, '拿出來');
    expect(goals.goals.single.saved, 500);
    expect(find.text('已從「日本旅行」拿出 300'), findsOneWidget);
    // With no month's share to put in, 撥入 asks how much.
    goals.typed = 40;
    await tap(tester, '撥入');
    expect(goals.goals.single.saved, 540);
  });

  testWidgets('at its target, 結束 comes first', (tester) async {
    await show(tester, goalOf(target: 300, opening: 300));
    expect(find.text('已經存到了'), findsOneWidget);
    expect(find.text('撥入'), findsNothing);
    await tap(tester, '結束');
    expect(ended, 1);
  });

  testWidgets('the latest first, a few until all are asked for, then what '
      'it began with', (tester) async {
    await show(
      tester,
      goalOf(
        target: 90000,
        opening: 50,
        puts: [for (var i = 1; i <= 8; i++) (day(2026, i, 5), i * 100)],
      ),
    );
    expect(find.text('+800'), findsOneWidget);
    expect(find.text('+200'), findsNothing);
    expect(find.text('開始時已有'), findsNothing);
    await tap(tester, '看全部 8 筆');
    expect(find.text('+100'), findsOneWidget);
    expect(find.text('開始時已有'), findsOneWidget);
    expect(find.textContaining('看全部'), findsNothing);
    expect(
      tester.getTopLeft(find.text('+800')).dy,
      lessThan(tester.getTopLeft(find.text('+100')).dy),
    );
  });

  testWidgets('one written by mistake is taken away, and put back', (
    tester,
  ) async {
    await show(tester, goalOf(target: 900, puts: [(day(2026, 9, 5), 100)]));
    await tester.tap(find.byTooltip('刪除 9/5 +100'));
    await tester.pumpAndSettle();
    expect(goals.goals.single.puts, isEmpty);
    expect(find.text('撥入紀錄'), findsNothing);
    await undo(tester);
    expect(find.text('+100'), findsOneWidget);
  });
}
