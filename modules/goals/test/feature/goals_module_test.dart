import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/feature/goal_page.dart';
import 'package:ledger_goals/src/feature/goals_looks.dart';
import 'package:ledger_goals/src/feature/goals_module.dart';
import 'package:ledger_goals/src/feature/goals_page.dart';
import 'package:shell/points.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  Contributions installed(FakeGoals goals) {
    final contributions = Contributions();
    GoalsModule.install(
      contributions,
      const ModuleHost(),
      reads: (_) => goals,
      looks: looksOf(goals),
    );
    return contributions;
  }

  Future<List<PageKey>> button(WidgetTester tester, FakeGoals goals) async {
    final opened = <PageKey>[];
    final entry = installed(goals).of(ShellPoints.moreEntries).single;
    await onScreen(
      tester,
      Builder(
        builder: (context) => entry.build(
          context,
          MoreContext(book: FakeFrame(goals), open: opened.add),
        ),
      ),
    );
    return opened;
  }

  test('its two pages, and its button after 投資與股息', () {
    final contributions = installed(FakeGoals(const []));
    final pages = contributions.of(ShellPoints.pages);
    expect(
      {for (final page in pages) page.key: page.parent},
      {GoalsPages.goals: null, GoalsPages.goal: GoalsPages.goals},
    );
    final more = contributions.of(ShellPoints.moreEntries).single;
    expect((more.group, more.key), (MoreGroup.reports, 'goals'));
    expect(more.order, greaterThan(MoreOrder.investments));
  });

  testWidgets('each page is built for the goal asked for', (tester) async {
    final goals = FakeGoals([goalOf(target: 900)]);
    final frame = FakeFrame(goals);
    for (final page in installed(goals).of(ShellPoints.pages)) {
      await onScreen(
        tester,
        Builder(
          builder: (context) => page.build(
            context,
            PageContext(book: frame, edits: frame, nav: frame, id: 'goal'),
          ),
        ),
      );
      expect(
        find.byType(page.key == GoalsPages.goals ? GoalsPage : GoalPage),
        findsOneWidget,
      );
      expect(find.text('日本旅行'), findsOneWidget);
    }
  });

  final due = goalOf(target: 3000, since: (2026, 10), due: (2026, 12));
  for (final (goals, line) in <(List<Goal>, String)>[
    (const [], '還沒設定'),
    ([due], '10 月還差 1,000'),
    (
      [
        due.withPuts([GoalPut(day(2026, 10, 2), 1000)]),
      ],
      '這個月存夠了',
    ),
    ([goalOf(target: 900), goalOf(id: 'b', target: 900)], '2 個目標'),
    ([due.closedAt(day(2026, 10, 3))], '還沒設定'),
  ]) {
    testWidgets('the button says $line and opens 存錢目標', (tester) async {
      final opened = await button(tester, FakeGoals(goals));
      expect(find.text(line), findsOneWidget);
      await tester.tap(find.text('存錢目標'));
      expect(opened, [GoalsPages.goals]);
    });
  }

  testWidgets('with amounts hidden, no figure is shown nor read out', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await button(tester, FakeGoals([due], hidden: true));
    final figures = RegExp('1,000|1000');
    expect(find.textContaining(figures), findsNothing);
    expect(find.bySemanticsLabel(figures), findsNothing);
    expect(find.bySemanticsLabel(RegExp('金額已隱藏')), findsOneWidget);
    semantics.dispose();
  });
}
