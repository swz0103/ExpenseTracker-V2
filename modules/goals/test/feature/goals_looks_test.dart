import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_goals/src/feature/goals_looks.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  test('amounts are dots while they are hidden, and read as hidden', () {
    final goals = FakeGoals(const []);
    final scope = scopeOf(goals);
    expect((scope.money(1200), scope.spoken(1200)), ('1,200', '1,200 元'));
    expect(scope.signedMoney(-1200), '−1,200');
    expect(scope.spokenChange(-1200), '負 1,200 元');
    goals.hidden = true;
    expect((scope.money(1200), scope.spoken(1200)), ('••••', '金額已隱藏'));
    expect(scope.signedMoney(1200), '••••');
    expect(scope.spokenChange(1200), '金額已隱藏');
  });

  test('what the goals share is cash, banks and wallets; never a card', () {
    expect(scopeOf(FakeGoals(const [], held: 5200)).held, 5200);
  });

  test("a goal's colour is the one it keeps, light and dark", () {
    addTearDown(() => Shade.dark = false);
    final goal = goalOf(target: 1);
    expect(GoalsScope.colorOf(goal).toARGB32(), goal.color);
    Shade.dark = true;
    expect(GoalsScope.colorOf(goal).toARGB32(), isNot(goal.color));
  });

  testWidgets('a change is told with 復原; one refused or that changed '
      'nothing is not', (tester) async {
    final goals = FakeGoals([goalOf(target: 1000)]);
    final scope = scopeOf(goals);
    late BuildContext page;
    await onScreen(
      tester,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
    );
    expect(scope.tell(page, '沒有變', () => goals.put('goal', 0)), isFalse);
    expect(scope.tell(page, '拿太多', () => goals.put('goal', -5)), isFalse);
    expect(goals.asked, ['refused']);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    expect(scope.tell(page, '已撥', () => goals.put('goal', 300)), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('已撥'), findsOneWidget);
    await undo(tester);
    expect(goals.goals.single.saved, 0);
  });

  testWidgets('a 復原 the book refuses says so, its page gone or not', (
    tester,
  ) async {
    final goals = FakeGoals([goalOf(target: 1000)]);
    final scope = scopeOf(goals);
    final leave = ValueNotifier(false);
    addTearDown(leave.dispose);
    late BuildContext page;
    await onScreen(
      tester,
      ValueListenableBuilder(
        valueListenable: leave,
        builder: (context, left, _) => left
            ? const SizedBox.expand()
            : Builder(
                key: const ValueKey('page'),
                builder: (context) {
                  page = context;
                  return const SizedBox.expand();
                },
              ),
      ),
    );
    scope.tell(page, '已撥', () {
      goals.put('goal', 300);
      return () => throw StateError('refused');
    });
    await tester.pumpAndSettle();
    leave.value = true;
    await tester.pump();
    await undo(tester);
    expect(goals.asked, ['refused']);
  });
}
