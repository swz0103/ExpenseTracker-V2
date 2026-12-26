import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goal_plan.dart';
import 'package:ledger_goals/src/feature/finished_goals.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

/// 已完成 on 存錢目標: a card each, two to a row, with when it was and how
/// long it took.
void main() {
  late FakeGoals goals;
  Future<void> show(WidgetTester tester, List<Goal> all) async {
    goals = FakeGoals(all);
    await onScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: FinishedGoals(
          scope: scopeOf(goals),
          plans: [for (final goal in all) GoalPlan(goal, goals.today)],
        ),
      ),
    );
  }

  final camera = goalOf(
    id: 'camera',
    name: '相機',
    target: 500,
    since: (2026, 4),
    puts: [(day(2026, 6, 3), 500)],
  );

  Finder checks() =>
      find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.check);

  testWidgets('each says when it was come to and how long it took, and the '
      'title what they hold in all', (tester) async {
    await show(tester, [
      camera,
      goalOf(id: 'chair', name: '椅子', target: 700, opening: 700),
      goalOf(
        id: 'bike',
        name: '腳踏車',
        target: 900,
        since: (2025, 11),
        puts: [(day(2025, 12, 30), 900)],
      ),
    ]);
    expect(find.text('一共存到 2,100'), findsOneWidget);
    expect(find.text('6 月存到 · 花 3 個月'), findsOneWidget);
    // Held from the start: no day to name.
    expect(find.text('已存到'), findsOneWidget);
    expect(find.text('2025 年 12 月存到 · 花 2 個月'), findsOneWidget);
    expect(checks(), findsNWidgets(3));
    // Two to a row, the third alone on the next and no wider.
    final [first, second, third] = [
      for (final card in find.byType(FinishedGoalCard).evaluate())
        tester.getRect(find.byWidget(card.widget)),
    ];
    expect(second.top, first.top);
    expect(third.top, greaterThan(first.bottom));
    expect(third.width, first.width);
  });

  testWidgets('one ended short of its target says so, with no check; ended '
      'after it was come to, it keeps its month', (tester) async {
    await show(tester, [
      goalOf(
        id: 'trip',
        target: 900,
        puts: [(day(2026, 6, 3), 400)],
      ).closedAt(day(2026, 7, 1)),
    ]);
    expect(find.text('7 月結束'), findsOneWidget);
    expect(checks(), findsNothing);
    await show(tester, [camera.closedAt(day(2026, 7, 1))]);
    expect(find.text('6 月存到 · 花 3 個月'), findsOneWidget);
    expect(checks(), findsOneWidget);
  });

  testWidgets('a card is one button, read whole, and opens its goal', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, [camera]);
    expect(find.bySemanticsLabel('相機 500 元 6 月存到 · 花 3 個月'), findsOneWidget);
    await tester.tap(find.text('相機'));
    expect(goals.asked, ['open goals.goal camera']);
    semantics.dispose();
  });
}
