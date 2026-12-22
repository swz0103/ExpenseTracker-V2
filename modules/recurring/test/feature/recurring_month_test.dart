import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/feature/recurring_rows.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

Recurring _on(
  int day,
  String id,
  int amount, {
  bool income = false,
  Set<DateTime> skipped = const {},
  DateTime? end,
}) => Recurring(
  id: id,
  name: id,
  amount: amount,
  day: day,
  income: income,
  account: 'bank',
  category: id,
  skipped: skipped,
  start: DateTime.utc(2026, 1, day),
  end: end,
);

/// The row of the item named [name].
Finder rowOf(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(RecurringDayRow));

/// The button [words] on the row of [name].
Finder on(String name, String words) =>
    find.descendant(of: rowOf(name), matching: find.text(words));

void main() {
  testWidgets('the days to book in their order, each under its heading: how '
      'far off, and what several come to', (tester) async {
    big(tester);
    await showMain(tester);
    expect(find.text('接下來 6 筆'), findsOneWidget);
    expect(find.text('過了 11 天  10/9 週五'), findsOneWidget);
    expect(find.text('過了 5 天  10/15 週四'), findsOneWidget);
    expect(find.text('今天  10/20 週二'), findsOneWidget);
    expect(find.text('5 天後  10/25 週日'), findsOneWidget);
    expect(find.text('合計 580'), findsOneWidget);
    expect(find.text('合計 999 · 收入 50,000'), findsOneWidget);
    final names = [
      for (final name in ['Netflix', '日本會員', '有線電視', '電話'])
        tester.getTopLeft(find.text(name)).dy,
    ];
    expect(names, [...names]..sort());
    // Come and not booked: 到期, where the others say how often.
    expect(find.text('到期 · 銀行'), findsNWidgets(2));
    expect(find.text('到期 · 美元'), findsNWidgets(2));
    expect(find.text('每月 25 日 · 銀行'), findsNWidgets(2));
    // Booked, let go or paused: not among them.
    expect(rowOf('房租'), findsNothing);
    expect(rowOf('社團'), findsNothing);
    expect(rowOf('健身房'), findsNothing);
  });

  testWidgets('a day come has 略過 and 入帳, each said with the item it is '
      'for; one to come waits', (tester) async {
    big(tester);
    final semantics = tester.ensureSemantics();
    final book = await showMain(tester);
    expect(find.text('入帳'), findsNWidgets(4));
    expect(on('電話', '入帳'), findsNothing);
    expect(find.bySemanticsLabel('入帳「Netflix」'), findsOneWidget);
    expect(find.bySemanticsLabel('略過「雜誌」'), findsOneWidget);
    await tester.tap(on('Netflix', '入帳'));
    await tester.tap(find.text('電話'));
    expect(book.asked, ['compose expense nf-10-9', 'edit phone']);
    semantics.dispose();
  });

  testWidgets('略過 lets the day go, told with 復原, which brings back that day '
      'of the item as it is by then', (tester) async {
    big(tester);
    final book = await showMain(tester);
    final skip = find.byKey(
      Keys.recurringSkip('mag', DateTime.utc(2026, 10, 9)),
    );
    await tester.tap(skip);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(book.asked, ['skip mag 9']);
    expect(find.text('已略過「雜誌」10/9'), findsOneWidget);
    expect(rowOf('雜誌'), findsNothing);
    // Its price changes while the note is up.
    book.items = [
      for (final r in book.items) r.id == 'mag' ? r.copyWith(amount: 150) : r,
    ];
    book.changes.notifyListeners();
    await tester.pump();
    await tester.tap(find.textContaining(Words.undo));
    await tester.pumpAndSettle();
    expect(book.asked.last, 'unskip mag 9');
    expect(rowOf('雜誌'), findsOneWidget);
    expect(book.items.singleWhere((r) => r.id == 'mag').amount, 150);
  });

  testWidgets('a refused change says so and changes nothing', (tester) async {
    big(tester);
    final book = await showMain(tester, planned()..refuse = true);
    await tester.tap(on('雜誌', '略過'));
    await tester.pumpAndSettle();
    expect(book.asked, ['skip mag 9', 'refused']);
    expect(find.textContaining('已略過「'), findsNothing);
    expect(rowOf('雜誌'), findsOneWidget);
  });

  testWidgets('with none waiting, the nearest of this month may be booked '
      'ahead, on a deeper tint; a later month\'s may not', (tester) async {
    big(tester);
    final book = await showMain(
      tester,
      FakeBook([_on(21, 'near', 100), _on(25, 'far', 100)]),
    );
    expect(find.text('明天  10/21 週三'), findsOneWidget);
    expect(find.text('入帳'), findsOneWidget);
    await tester.tap(on('near', '入帳'));
    expect(book.asked, ['compose expense near-10-21']);
    double tint(String name) => tester
        .widget<TimelineRecord>(
          find.descendant(
            of: rowOf(name),
            matching: find.byType(TimelineRecord),
          ),
        )
        .tint;
    expect(tint('near'), greaterThan(tint('far')));
    await step(tester, Words.nextMonth);
    expect(find.text('接下來 2 筆'), findsOneWidget);
    expect(find.text('入帳'), findsNothing);
  });

  testWidgets('a month gone by says what was not booked, and it still can be', (
    tester,
  ) async {
    big(tester);
    final book = await showMain(
      tester,
      FakeBook(
        [_on(9, 'late', 100)],
        opens: {'late': DateTime.utc(2026, 9, 1)},
      ),
    );
    // Told on this month, and a tap goes there.
    await tester.tap(find.text('更早還有沒入帳的'));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 9 月'), findsOneWidget);
    expect(find.text('還沒入帳 1 筆'), findsOneWidget);
    expect(find.text('更早還有沒入帳的'), findsNothing);
    await tester.tap(find.text('入帳'));
    expect(book.asked, ['compose expense late-9-9']);
  });

  testWidgets('nothing left to book, nothing asked for, and nothing at all', (
    tester,
  ) async {
    big(tester);
    final rent = _on(1, 'rent', 100);
    final day = DateTime.utc(2026, 10, 1);
    await showMain(
      tester,
      FakeBook(
        [rent],
        booked: {
          'rent': {day: bookingOf(rent, day)},
        },
      ),
    );
    expect(find.text('這個月都處理好了'), findsOneWidget);
    await showMain(
      tester,
      FakeBook([rent], opens: {'rent': DateTime.utc(2026, 11, 1)}),
    );
    expect(find.text('這個月不用記'), findsOneWidget);
    await showMain(
      tester,
      FakeBook([_on(1, 'over', 100, end: DateTime.utc(2026, 5, 1))]),
    );
    expect(find.text('這個月沒有定期交易'), findsOneWidget);
  });

  testWidgets('R87-1: a day before the first open month offers nothing to '
      'book and is not 到期', (tester) async {
    big(tester);
    final book = FakeBook(
      [nf, mag],
      worths: {'nf': 480},
      opens: {'mag': DateTime.utc(2026, 11, 1)},
    );
    await showMain(tester, book);
    expect(find.text('接下來 1 筆'), findsOneWidget);
    expect(find.text('到期 · 美元'), findsOneWidget);
    expect(find.text('到期 · 銀行'), findsNothing);
    expect(find.text('入帳'), findsOneWidget);
    expect(find.text('略過'), findsOneWidget);
    // 還沒扣: Netflix only.
    expect(find.text('480'), findsWidgets);
    expect(find.text('不用記 1 筆'), findsOneWidget);
    final only = FakeBook([mag], opens: {'mag': DateTime.utc(2026, 11, 1)});
    await showMain(tester, only);
    expect(find.textContaining('到期'), findsNothing);
    expect(find.text('入帳'), findsNothing);
    // Nothing to book: not 過了 11 天 (R90-4).
    expect(find.textContaining('過了'), findsNothing);
  });

  testWidgets('R87-4: a day\'s 合計 is its spending, its income apart, and '
      'both are said in words', (tester) async {
    big(tester);
    final semantics = tester.ensureSemantics();
    await showMain(
      tester,
      FakeBook([_on(5, 'pay', 50000, income: true), _on(5, 'rent', 12000)]),
    );
    await step(tester, Words.nextMonth);
    expect(find.text('16 天後  11/5 週四'), findsOneWidget);
    expect(find.text('合計 12,000 · 收入 50,000'), findsOneWidget);
    expect(find.textContaining('62,000'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('合計 12,000 元 · 收入 50,000 元')),
      findsOneWidget,
    );
    // An income in green with its +, spending in ink.
    expect(
      tester.widget<Text>(find.text('+50,000')).style!.color,
      deepOf(AppColors.positive),
    );
    expect(
      tester.widget<Text>(find.text('12,000').last).style!.color,
      AppColors.ink,
    );
    semantics.dispose();
  });

  testWidgets('R95-5: a day\'s 合計 leaves out an item let go, as 本月合計 '
      'does', (tester) async {
    big(tester);
    await showMain(
      tester,
      FakeBook([
        _on(9, 'a', 800),
        _on(9, 'b', 500, skipped: {DateTime.utc(2026, 11, 9)}),
        _on(9, 'c', 70),
      ]),
    );
    await step(tester, Words.nextMonth);
    expect(find.text('合計 870'), findsOneWidget);
    await openTab(tester, '全部項目');
    expect(find.text('3 項 · 11 月合計 870'), findsOneWidget);
  });
}
