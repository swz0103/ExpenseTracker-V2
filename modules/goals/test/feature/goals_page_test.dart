import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/feature/finished_goals.dart';
import 'package:ledger_goals/src/feature/goal_row.dart';
import 'package:ledger_goals/src/feature/goals_page.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  late FakeGoals goals;
  Future<void> show(WidgetTester tester, List<Goal> list) {
    goals = FakeGoals(list);
    return onScreen(tester, GoalsPage(scope: scopeOf(goals)));
  }

  final trip = goalOf(
    id: 'trip',
    target: 3000,
    since: (2026, 10),
    due: (2026, 12),
  );
  final phone = goalOf(
    id: 'phone',
    name: '換手機',
    target: 800,
    since: (2026, 10),
    due: (2026, 11),
  );
  final rainy = goalOf(id: 'rainy', name: '備用金', target: 9000);

  testWidgets('with none, it says what one is for and opens the form', (
    tester,
  ) async {
    await show(tester, const []);
    expect(find.textContaining('每個月該存的會幫你算好'), findsOneWidget);
    await tester.tap(find.text('新增目標'));
    await tester.pumpAndSettle();
    expect(find.text('什麼時候要'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(goals.asked, isEmpty);
  });

  testWidgets('the one due first at the top, those over at the foot', (
    tester,
  ) async {
    await show(tester, [
      rainy,
      goalOf(id: 'done', name: '相機', target: 500, opening: 500),
      trip,
      phone,
    ]);
    double top(String words) => tester.getTopLeft(find.text(words)).dy;
    final down = [
      for (final words in ['換手機', '日本旅行', '備用金', '已完成', '相機']) top(words),
    ];
    expect(down, [...down]..sort());
    expect(find.byType(FinishedGoalCard), findsOneWidget);
    // Money is in one already: that it moves no balance was seen.
    expect(find.text('只是分開記，帳戶餘額不變'), findsNothing);
  });

  testWidgets('only finished ones: no line of those still going', (
    tester,
  ) async {
    await show(tester, [goalOf(target: 500, opening: 500)]);
    expect(find.byType(GoalRow), findsNothing);
  });

  testWidgets('一次撥入 puts every share in, and one 復原 takes all back', (
    tester,
  ) async {
    await show(tester, [trip, phone, rainy]);
    expect(find.text('只是分開記，帳戶餘額不變'), findsOneWidget);
    await tester.tap(find.text('一次撥入'));
    await tester.pumpAndSettle();
    expect([for (final goal in goals.goals) goal.saved], [1000, 400, 0]);
    expect(find.text('已撥 1,400 到 2 個目標'), findsOneWidget);
    expect(find.text('這個月存夠了'), findsOneWidget);
    await undo(tester);
    expect([for (final goal in goals.goals) goal.puts], everyElement(isEmpty));
  });

  testWidgets('a goal kept in the form opens its own page', (tester) async {
    await show(tester, [trip]);
    await tester.tap(find.byTooltip('新增目標'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '換手機');
    goals.typed = 12000;
    await tester.tap(find.text('目標金額 0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(goals.goals.last.name, '換手機');
    expect(goals.asked.last, 'open goals.goal ${goals.goals.last.id}');
  });

  testWidgets('back is the frame\'s', (tester) async {
    await show(tester, [trip]);
    await tester.tap(find.byTooltip('返回'));
    expect(goals.asked, ['back']);
  });
}
