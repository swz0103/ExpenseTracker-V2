import 'package:flutter/widgets.dart';
import 'package:ledger_recurring/model/recurring.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

void main() {
  group('定期交易\'s calendar and its day', () {
    testWidgets('a day due books, or lets go and brings back', (tester) async {
      big(tester);
      final book = await showMain(tester);
      await tapDay(tester, 9);
      expect(find.text('過了 11 天'), findsOneWidget);
      expect(find.text('銀行 · 到期'), findsOneWidget);
      expect(find.text('美元 · 到期'), findsOneWidget);
      await tester.tap(find.text('入帳').first);
      await tester.tap(find.text('略過').last);
      await tester.pumpAndSettle();
      expect(book.asked, ['compose expense nf-10-9', 'skip mag 9']);
      expect(find.text('已略過 10/9，可在月曆上恢復'), findsOneWidget);
      expect(find.text('已略過 · 不會再記'), findsOneWidget);
      await tester.tap(find.text(Words.unarchive));
      await tester.pumpAndSettle();
      expect(book.asked.last, 'unskip mag 9');
      expect(find.text('略過'), findsNWidgets(2));
    });

    testWidgets('a refused change says so and changes nothing', (tester) async {
      big(tester);
      final book = planned()..refuse = true;
      await showMain(tester, book);
      await tapDay(tester, 9);
      await tester.tap(find.text('略過').last);
      await tester.pumpAndSettle();
      expect(book.asked, ['skip mag 9', 'refused']);
      expect(find.textContaining('可在月曆上恢復'), findsNothing);
    });

    testWidgets('a day booked opens its entry; a day let go says so; a day '
        'with nothing offers to add one', (tester) async {
      big(tester);
      final book = await showMain(tester);
      await tapDay(tester, 1);
      expect(find.text('已入帳'), findsOneWidget);
      expect(find.text('已入帳 · 10/1'), findsOneWidget);
      await tester.tap(find.text('房租'));
      await tapDay(tester, 12);
      expect(find.text('已略過'), findsOneWidget);
      await tester.tap(find.text('社團'));
      await tapDay(tester, 2);
      expect(find.text('這天沒有固定交易'), findsOneWidget);
      await tester.tap(find.text('＋ 新增'));
      await tapDay(tester, 30);
      expect(find.text('10 天後'), findsOneWidget);
      expect(book.asked, ['show rent-10-1', 'edit club null', 'edit null 2']);
    });

    testWidgets('on the dark theme too', (tester) async {
      big(tester);
      Shade.dark = true;
      addTearDown(() => Shade.dark = false);
      await showMain(tester);
      expect(find.text('有線電視'), findsOneWidget);
    });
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
    await tapDay(tester, 9);
    expect(find.text('銀行 · 開始記這筆之前，不用記'), findsOneWidget);
    expect(find.text('美元 · 到期'), findsOneWidget);
    expect(find.text('入帳'), findsOneWidget);
    expect(find.text('略過'), findsOneWidget);
    // 還沒扣: Netflix only.
    expect(find.text('480'), findsWidgets);
    final only = FakeBook([mag], opens: {'mag': DateTime.utc(2026, 11, 1)});
    await showMain(tester, only);
    await tapDay(tester, 9);
    expect(find.text('到期'), findsNothing);
    expect(find.text('入帳'), findsNothing);
    // Nothing to book: not 過了 11 天 (R90-4).
    expect(find.text('不用記'), findsOneWidget);
    expect(find.text('過了 11 天'), findsNothing);
  });

  testWidgets('R87-4: a day\'s 合計 is its spending, its income apart', (
    tester,
  ) async {
    big(tester);
    Recurring on5(String id, String name, int amount, {bool income = false}) =>
        Recurring(
          id: id,
          name: name,
          amount: amount,
          day: 5,
          income: income,
          account: 'bank',
          category: id,
          start: DateTime.utc(2026, 1, 5),
        );
    final book = FakeBook([
      on5('pay', '薪水', 50000, income: true),
      on5('rent', '房租', 12000),
    ]);
    await showMain(tester, book);
    await tester.tap(find.byTooltip(Words.nextMonth));
    await tester.pumpAndSettle();
    await tapDay(tester, 5);
    expect(find.text('16 天後 · 合計 12,000 · 收入 50,000'), findsOneWidget);
    expect(find.textContaining('62,000'), findsNothing);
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
    await tester.tap(find.byTooltip(Words.previousMonth));
    await tester.pumpAndSettle();
    await tapDay(tester, 9);
    expect(find.text('銀行 · 開始記這筆之前，不用記'), findsNWidgets(2));
    expect(find.textContaining('第一期'), findsNothing);
  });

  testWidgets('R90-4: a day with nothing to book says so, not how long ago '
      'nor what it comes to', (tester) async {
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
    final b = item('b', 1200);
    final opens = {
      'a': DateTime.utc(2026, 10, 1),
      'b': DateTime.utc(2026, 10, 1),
    };
    await showMain(tester, FakeBook([a, b], opens: opens));
    await tester.tap(find.byTooltip(Words.previousMonth));
    await tester.pumpAndSettle();
    await tapDay(tester, 5);
    expect(find.text('不用記'), findsOneWidget);
    expect(find.textContaining('過了'), findsNothing);
    expect(find.textContaining('合計'), findsNothing);
    // Booked mixed with not asked for: the booked one's words.
    final mixed = FakeBook(
      [a, b],
      opens: {'b': DateTime.utc(2026, 10, 1)},
      booked: {
        'a': {DateTime.utc(2026, 9, 5): bookingOf(a, DateTime.utc(2026, 9, 5))},
      },
    );
    await tester.pumpWidget(const SizedBox());
    await showMain(tester, mixed);
    await tester.tap(find.byTooltip(Words.previousMonth));
    await tester.pumpAndSettle();
    await tapDay(tester, 5);
    expect(find.text('已入帳'), findsOneWidget);
    expect(find.textContaining('合計'), findsNothing);
  });

  testWidgets('R95-5: a day\'s 合計 leaves out an item let go, as 本月合計 '
      'does', (tester) async {
    big(tester);
    Recurring on9(String id, int amount, {Set<DateTime> skipped = const {}}) =>
        Recurring(
          id: id,
          name: id,
          amount: amount,
          day: 9,
          account: 'bank',
          category: id,
          start: DateTime.utc(2026, 1, 9),
          skipped: skipped,
        );
    final book = FakeBook([
      on9('a', 800),
      on9('b', 500, skipped: {DateTime.utc(2026, 11, 9)}),
    ]);
    await showMain(tester, book);
    await tester.tap(find.byTooltip(Words.nextMonth));
    await tester.pumpAndSettle();
    await tapDay(tester, 9);
    expect(find.text('20 天後 · 合計 800'), findsOneWidget);
  });
}
