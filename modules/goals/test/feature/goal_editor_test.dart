import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/feature/goal_editor.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  late FakeGoals goals;
  final kept = <String?>[];
  Future<void> open(
    WidgetTester tester, {
    Goal? goal,
    List<Goal> others = const [],
  }) async {
    goals = FakeGoals([?goal, ...others]);
    kept.clear();
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              kept.add(await editGoal(context, scopeOf(goals), goal: goal)),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String words) async {
    await tester.tap(find.text(words));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String row, int amount) async {
    goals.typed = amount;
    await tap(tester, row);
  }

  testWidgets('a new goal: a name, an amount and a year from now', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), ' 換手機 ');
    await type(tester, '目標金額 0', 12000);
    expect(find.text('每月要 1,000'), findsOneWidget);
    expect(find.text('2027 年 9 月底前'), findsOneWidget);
    await tap(tester, '儲存');
    final goal = goals.goals.single;
    expect((goal.name, goal.target, goal.opening), ('換手機', 12000, 0));
    expect((goal.since, goal.due), (day(2026, 10, 1), day(2027, 9, 1)));
    expect(goal.icon, 'piggy');
    expect(goal.color, AppColors.categoryColors.first.toARGB32());
    expect(kept, [goal.id]);
  });

  testWidgets('it begins in a colour no other goal has', (tester) async {
    final colors = AppColors.categoryColors;
    await open(
      tester,
      others: [goalOf(target: 1, color: colors.first.toARGB32())],
    );
    final chosen = tester
        .widgetList<SwatchButton>(find.byType(SwatchButton))
        .singleWhere((swatch) => swatch.selected);
    expect(chosen.color, colors[1]);
  });

  testWidgets('without a name or an amount it says what is missing', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, '儲存');
    expect(find.textContaining('說明'), findsOneWidget);
    expect(goals.goals, isEmpty);
    expect(kept, isEmpty);
  });

  testWidgets('the month by a pill or from the months, never before this '
      'one; 不設期限 has none, and comes back to the last', (tester) async {
    await open(tester);
    await tap(tester, '3 個月');
    expect(find.text('2026 年 12 月底前'), findsOneWidget);
    await tap(tester, '2026 年 12 月底前');
    await tap(tester, '2027 年');
    await tap(tester, '1 月');
    expect(find.text('2027 年 1 月底前'), findsOneWidget);
    // No month before this one can be picked.
    await tap(tester, '2027 年 1 月底前');
    await tap(tester, '2026 年');
    await tap(tester, '9 月');
    await tap(tester, '10 月');
    expect(find.text('2026 年 10 月底前'), findsOneWidget);
    await tap(tester, '不設期限');
    expect(find.textContaining('底前'), findsNothing);
    await tap(tester, '不設期限');
    expect(find.text('2026 年 10 月底前'), findsOneWidget);
  });

  testWidgets('another icon and colour, and what is there already', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await tester.enterText(find.byType(TextField), '換手機');
    await type(tester, '目標金額 0', 12000);
    await tester.tap(find.bySemanticsLabel('換圖示'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('圖示：手機'));
    await tester.pumpAndSettle();
    // Chosen, the icons are put away again.
    expect(find.bySemanticsLabel('圖示：手機'), findsNothing);
    await tester.tap(find.byType(SwatchButton).at(2));
    await tester.pumpAndSettle();
    await type(tester, '已經有的', 6000);
    expect(find.text('6,000'), findsOneWidget);
    expect(find.text('每月要 500'), findsOneWidget);
    await tap(tester, '儲存');
    final goal = goals.goals.single;
    expect((goal.icon, goal.opening), ('phone', 6000));
    expect(goal.color, AppColors.categoryColors[2].toARGB32());
    semantics.dispose();
  });

  final trip = goalOf(
    target: 6000,
    since: (2026, 5),
    due: (2026, 8),
    puts: [(day(2026, 6, 1), 900)],
  );

  testWidgets('one changed keeps what was put in and when it was set; its '
      'own past month may stay', (tester) async {
    await open(tester, goal: trip);
    expect(find.text('編輯目標'), findsOneWidget);
    expect(find.text('2026 年 8 月底前'), findsOneWidget);
    await tap(tester, '2026 年 8 月底前');
    await tap(tester, '7 月');
    await tap(tester, '8 月');
    expect(find.text('2026 年 8 月底前'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '東京');
    await tap(tester, '儲存');
    final goal = goals.goals.single;
    expect((goal.name, goal.saved), ('東京', 900));
    expect((goal.since, goal.due), (trip.since, trip.due));
    expect(kept, ['goal']);
  });

  testWidgets('a change is not lost by leaving; none, it just closes', (
    tester,
  ) async {
    await open(tester, goal: trip);
    await tap(tester, '取消');
    expect(kept, [null]);
    await open(tester, goal: trip);
    await tester.enterText(find.byType(TextField), '東京');
    await tester.pump();
    await tap(tester, '取消');
    expect(kept, isEmpty);
    expect(goals.goals.single.name, '日本旅行');
  });

  testWidgets('an amount typed after the form is gone changes nothing', (
    tester,
  ) async {
    await open(tester, goal: trip);
    goals.typed = null;
    await tap(tester, '目標金額 6000');
    expect(find.text('目標金額 6000'), findsOneWidget);
  });
}
