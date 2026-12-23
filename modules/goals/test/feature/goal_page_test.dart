import 'package:design/keys.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';
import 'package:ledger_goals/src/feature/goal_page.dart';
import 'package:ledger_goals/src/feature/goal_puts.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  late FakeGoals goals;
  Future<void> show(WidgetTester tester, Goal goal, {String id = 'goal'}) {
    goals = FakeGoals([goal]);
    return onScreen(tester, GoalPage(scope: scopeOf(goals), id: id));
  }

  Future<void> choose(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.menu(item)));
    await tester.pumpAndSettle();
  }

  final due = goalOf(
    target: 6000,
    since: (2026, 8),
    due: (2027, 1),
    puts: [(day(2026, 8, 31), 500), (day(2026, 9, 30), 500)],
  );

  testWidgets('its name on top, then how it stands, the way there, and '
      'putting money in', (tester) async {
    await show(tester, due);
    double top(Finder what) => tester.getTopLeft(what).dy;
    final down = [
      top(find.text('日本旅行')),
      top(find.text('里程碑')),
      top(find.byType(GoalPutCard)),
      top(find.text('撥入紀錄')),
    ];
    expect(down, [...down]..sort());
  });

  testWidgets('結束 keeps what it holds and puts away putting in; it can '
      'start again', (tester) async {
    await show(tester, due);
    await choose(tester, '結束');
    expect(goals.goals.single.closedOn, goals.today);
    expect(goals.goals.single.saved, 1000);
    expect(find.text('已結束「日本旅行」'), findsOneWidget);
    expect(find.byType(GoalPutCard), findsNothing);
    await choose(tester, '再開始存');
    expect(goals.goals.single.closed, isFalse);
    expect(find.byType(GoalPutCard), findsOneWidget);
    await undo(tester);
    expect(goals.goals.single.closed, isTrue);
  });

  testWidgets('one at its target is ended from its card', (tester) async {
    await show(tester, goalOf(target: 500, opening: 500));
    await tester.tap(find.text('結束'));
    await tester.pumpAndSettle();
    expect(goals.goals.single.closed, isTrue);
  });

  testWidgets('刪除 leaves the page, and 復原 puts it back', (tester) async {
    await show(tester, due);
    await choose(tester, '刪除');
    expect(goals.goals, isEmpty);
    expect(goals.asked, ['back']);
    expect(find.text('這個目標已經刪除'), findsOneWidget);
    await undo(tester);
    expect(goals.goals.single.name, '日本旅行');
    expect(find.text('里程碑'), findsOneWidget);
  });

  testWidgets('編輯 opens its form', (tester) async {
    await show(tester, due);
    await choose(tester, '編輯');
    expect(find.text('編輯目標'), findsOneWidget);
  });

  group('what is said ahead', () {
    List<String> of(Goal goal) {
      final goals = FakeGoals([goal]);
      return outlookOf(scopeOf(goals), GoalPlan(goal, goals.today));
    }

    test('late: when it would be there, and what being in time takes', () {
      expect(of(due), ['照最近的速度，約 2027 年 7 月存到，晚 6 個月', '要準時，每月要存 1,250']);
    });

    test('in time: only when it would be there', () {
      expect(
        of(
          goalOf(
            target: 6000,
            since: (2026, 8),
            due: (2027, 1),
            puts: [(day(2026, 8, 31), 2000), (day(2026, 9, 30), 2000)],
          ),
        ),
        ['照最近的速度，約 2026 年 10 月存到'],
      );
    });

    test('nothing put in lately: no month can be said', () {
      expect(of(goalOf(target: 6000, since: (2026, 5), due: (2026, 12))), [
        '最近 3 個月沒有存，算不出什麼時候存到',
        '要準時，每月要存 2,000',
      ]);
    });

    test('ended or there: nothing', () {
      expect(of(due.closedAt(day(2026, 10, 1))), isEmpty);
      expect(of(goalOf(target: 500, opening: 500)), isEmpty);
    });
  });
}
