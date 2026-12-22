import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/feature/recurring_settled.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

void main() {
  /// [words] in the line or under it.
  Finder inside(String words) => find.descendant(
    of: find.byType(RecurringSettled),
    matching: find.textContaining(words),
  );

  testWidgets('one line: how many are booked and what they come to, and how '
      'many were let go; a tap opens it, another folds it', (tester) async {
    big(tester);
    final semantics = tester.ensureSemantics();
    final book = await showMain(tester);
    expect(inside('已入帳 1 筆'), findsOneWidget);
    expect(inside('支出 12,000 · 已略過 1 筆'), findsOneWidget);
    expect(
      find.bySemanticsLabel('已入帳 1 筆，支出 12,000 元，已略過 1 筆'),
      findsOneWidget,
    );
    expect(inside('房租'), findsNothing);
    await tapSettled(tester);
    expect(inside('已入帳 · 10/1'), findsOneWidget);
    expect(inside('已略過 · 10/12'), findsOneWidget);
    // Booked: its entry; let go: the item.
    await tester.tap(inside('房租'));
    await tester.tap(inside('社團'));
    expect(book.asked, ['show rent-10-1', 'edit club']);
    await tapSettled(tester);
    expect(inside('房租'), findsNothing);
    semantics.dispose();
  });

  testWidgets('恢復 asks for a day let go again', (tester) async {
    big(tester);
    final book = await showMain(tester);
    await tapSettled(tester);
    await tester.tap(find.text(Words.unarchive));
    await tester.pumpAndSettle();
    expect(book.asked, ['unskip club 12']);
    expect(find.text('接下來 7 筆'), findsOneWidget);
    expect(inside('已略過'), findsNothing);
  });

  testWidgets('in dots, and said as hidden, while amounts are hidden', (
    tester,
  ) async {
    big(tester);
    final semantics = tester.ensureSemantics();
    await showMain(tester, planned()..hidden = true);
    expect(inside('支出 •••• · 已略過 1 筆'), findsOneWidget);
    expect(find.bySemanticsLabel('已入帳 1 筆，支出 金額已隱藏，已略過 1 筆'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('income and spending apart, never added together (R87-4)', (
    tester,
  ) async {
    big(tester);
    final first = DateTime.utc(2026, 10, 1);
    final wage = Recurring(
      id: 'pay',
      name: '薪水',
      amount: 50000,
      day: 1,
      income: true,
      account: 'bank',
      category: 'pay',
      start: DateTime.utc(2026, 1, 1),
    );
    await showMain(
      tester,
      FakeBook(
        [rent, wage],
        booked: {
          'rent': {first: bookingOf(rent, first)},
          'pay': {first: bookingOf(wage, first)},
        },
      ),
    );
    expect(inside('支出 12,000 · 收入 50,000'), findsOneWidget);
    // Nothing left to book: open from the start.
    expect(inside('房租'), findsOneWidget);
    expect(inside('薪水'), findsOneWidget);
  });

  testWidgets('R90-2: an item that ended before it was added, and a start '
      'set back, are not said to be before their first period', (tester) async {
    big(tester);
    Recurring item(String id, {DateTime? end}) => Recurring(
      id: id,
      name: id,
      amount: 100,
      day: 9,
      account: 'bank',
      category: id,
      start: DateTime.utc(2026, 1, 9),
      end: end,
    );
    final book = FakeBook(
      [item('ended', end: DateTime.utc(2026, 9, 30)), item('back')],
      opens: {
        'ended': DateTime.utc(2026, 10, 1),
        'back': DateTime.utc(2026, 10, 1),
      },
    );
    await showMain(tester, book);
    await step(tester, Words.previousMonth);
    expect(inside('不用記 2 筆'), findsOneWidget);
    expect(find.text('開始記這筆之前，不用記'), findsNWidgets(2));
    expect(find.textContaining('第一期'), findsNothing);
    // R90-4: nor how long ago, nor what they come to.
    expect(find.textContaining('過了'), findsNothing);
    expect(inside('支出'), findsNothing);
    expect(inside('合計'), findsNothing);
  });

  testWidgets('R90-4: booked with one not asked for: the booked one\'s words '
      'first, and its sum alone', (tester) async {
    big(tester);
    Recurring item(String id, int amount) => Recurring(
      id: id,
      name: id,
      amount: amount,
      day: 5,
      account: 'bank',
      category: id,
      start: DateTime.utc(2026, 1, 5),
    );
    final a = item('a', 800);
    final day = DateTime.utc(2026, 9, 5);
    await showMain(
      tester,
      FakeBook(
        [a, item('b', 1200)],
        opens: {'b': DateTime.utc(2026, 10, 1)},
        booked: {
          'a': {day: bookingOf(a, day)},
        },
      ),
    );
    await step(tester, Words.previousMonth);
    expect(find.text('這個月都處理好了'), findsOneWidget);
    expect(inside('已入帳 1 筆'), findsOneWidget);
    expect(inside('支出 800 · 不用記 1 筆'), findsOneWidget);
  });
}
