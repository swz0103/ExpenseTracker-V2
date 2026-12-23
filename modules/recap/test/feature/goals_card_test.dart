import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/ledger_recap.dart';
import 'package:ledger_recap/src/calc/recap.dart';
import 'package:ledger_recap/src/feature/goal_route.dart';
import 'package:ledger_recap/src/feature/goals_card.dart';

import '../support/screen.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    RecapGoal main, [
    List<RecapGoal> others = const [],
  ]) => onCard(
    tester,
    GoalsCard(
      scope: scopeOf(FakeReads(const [])),
      month: month,
      story: GoalsStory(main, others),
    ),
  );

  testWidgets('how far it is, what was put in, how long the rest takes and '
      'what each month needs', (tester) async {
    await show(tester, goalOf(monthly: 250));
    expect(find.text('旅行'), findsOneWidget);
    expect(find.text('走到 50%'), findsOneWidget);
    expect(find.text('500 / 1,000'), findsOneWidget);
    expect(find.text('9 月存了 100'), findsOneWidget);
    expect(find.text('照這個速度，再 5 個月就到'), findsOneWidget);
    expect(find.text('想準時到，每月要存 250'), findsOneWidget);
    expect(find.text('其他目標'), findsNothing);
    expect(tester.widget<GoalRoute>(find.byType(GoalRoute)).share, 0.5);
  });

  testWidgets('nothing put in, or some taken out, tells no pace', (
    tester,
  ) async {
    await show(tester, goalOf(put: 0));
    expect(find.text('9 月沒有存進去'), findsOneWidget);
    expect(find.textContaining('照這個速度'), findsNothing);
    await show(tester, goalOf(put: -50));
    expect(find.text('9 月拿出 50'), findsOneWidget);
  });

  testWidgets('one that is there says so, and one past its month too', (
    tester,
  ) async {
    await show(tester, goalOf(saved: 1000, monthly: 0));
    expect(find.text('存到了'), findsOneWidget);
    expect(find.textContaining('想準時到'), findsNothing);
    await show(tester, goalOf(late: true, monthly: 9));
    expect(find.text('過了期限，還沒存到'), findsOneWidget);
    expect(find.textContaining('想準時到'), findsNothing);
  });

  testWidgets('three others at most, each with how far it is', (tester) async {
    await show(tester, goalOf(), [
      goalOf(name: '甲', saved: 250),
      goalOf(name: '乙', saved: 1000),
      goalOf(name: '丙', saved: 0),
      goalOf(name: '丁'),
    ]);
    expect(find.text('走到 25%'), findsOneWidget);
    expect(find.text('存到了'), findsOneWidget);
    expect(find.text('走到 0%'), findsOneWidget);
    expect(find.text('丁'), findsNothing);
  });
}
