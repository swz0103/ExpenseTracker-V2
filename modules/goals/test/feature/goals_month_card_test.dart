import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/calc/goals_month.dart';
import 'package:ledger_goals/src/feature/goals_month_card.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  var pressed = 0;
  Future<void> show(
    WidgetTester tester,
    List<Goal> list, {
    int held = 1000000,
  }) {
    pressed = 0;
    final goals = FakeGoals(list, held: held);
    return onScreen(
      tester,
      GoalsMonthCard(
        scope: scopeOf(goals),
        goals: GoalsMonth(goals.goals, goals.today),
        onPutAll: () => pressed++,
      ),
    );
  }

  final due = goalOf(
    target: 3000,
    since: (2026, 10),
    due: (2026, 12),
    puts: [(day(2026, 10, 2), 400)],
  );

  testWidgets('what the month asks for, what is in and what is left', (
    tester,
  ) async {
    await show(tester, [due]);
    expect(find.text('10 月要存'), findsOneWidget);
    expect(find.text('1,000'), findsOneWidget);
    expect(find.text('已撥 400'), findsOneWidget);
    expect(find.text('還差 600'), findsOneWidget);
    expect(find.text('目標裡一共 400'), findsOneWidget);
    expect(find.textContaining('比帳戶裡的錢多'), findsNothing);
    await tester.tap(find.text('一次撥入'));
    expect(pressed, 1);
  });

  testWidgets('with the month put in, 這個月存夠了 and no button; what is '
      'past it is said', (tester) async {
    await show(tester, [
      goalOf(
        target: 3000,
        since: (2026, 10),
        due: (2026, 12),
        puts: [(day(2026, 10, 2), 1500)],
      ),
    ]);
    expect(find.text('這個月存夠了'), findsOneWidget);
    expect(find.text('一次撥入'), findsNothing);
    expect(find.text('已撥 1,000'), findsOneWidget);
    expect(find.text('另外多存了 500'), findsOneWidget);
    expect(find.textContaining('還差'), findsNothing);
  });

  testWidgets('no month asks for anything: what the goals hold, and what '
      'was put in', (tester) async {
    await show(tester, [
      goalOf(target: 9000, opening: 2000, puts: [(day(2026, 10, 1), 700)]),
    ]);
    expect(find.text('目標裡一共'), findsOneWidget);
    expect(find.text('2,700'), findsOneWidget);
    expect(find.text('10 月存了 700'), findsOneWidget);
    expect(find.text('一次撥入'), findsNothing);
  });

  testWidgets('goals that hold more than the accounts do are told', (
    tester,
  ) async {
    await show(tester, [due], held: 150);
    expect(find.textContaining('比帳戶裡的錢多 250'), findsOneWidget);
    await show(tester, [due], held: 400);
    expect(find.textContaining('比帳戶裡的錢多'), findsNothing);
  });
}
