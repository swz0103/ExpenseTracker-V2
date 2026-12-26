import 'package:design/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/lottery_page.dart';

import '../support/screen.dart';
import '../support/period.dart';

void main() {
  late FakeFrame frame;

  Future<FakeBook> show(WidgetTester tester, FakeBook book) async {
    frame = FakeFrame(today: book.day);
    await onScreen(tester, LotteryPage(scope: scopeOf(book, frame)));
    return book;
  }

  /// Puts the sheet on top away.
  Future<void> putAway(WidgetTester tester) async {
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  }

  testWidgets('the last draw first: what was won, by which, how to claim, '
      'and the numbers', (tester) async {
    final book = await show(tester, FakeBook(autumnEntries));
    expect(shownPeriod('2026 年 9 月到 10 月'), findsOneWidget);
    expect(find.text('2 張中獎'), findsOneWidget);
    expect(find.text('1,200'), findsOneWidget);
    expect(find.text('領到 3/5 · 還有 73 天'), findsOneWidget);
    expect(find.text('五獎 · 全聯'), findsOneWidget);
    expect(find.text('六獎'), findsOneWidget);
    // How to claim and the numbers are a tap away.
    expect(find.text('紙本發票'), findsNothing);
    expect(find.text('97606522'), findsNothing);
    await tester.tap(find.text('怎麼領'));
    await tester.pumpAndSettle();
    expect(find.text('紙本發票'), findsOneWidget);
    await putAway(tester);
    await tester.tap(find.text('中獎號碼'));
    await tester.pumpAndSettle();
    expect(find.text('97606522'), findsOneWidget);
    expect(find.textContaining('雲端專屬獎'), findsOneWidget);
    await putAway(tester);
    // They are here already: nothing is asked of the network.
    expect(book.asked, isEmpty);
    await tester.tap(find.byTooltip('返回'));
    expect(frame.asked, ['back']);
  });

  testWidgets('those that did not win are a tap away, each opening its '
      'entry', (tester) async {
    await show(tester, FakeBook(autumnEntries));
    expect(find.text('AC55555555'), findsNothing);
    await tester.tap(find.text('沒中的 2 張'));
    await tester.pumpAndSettle();
    expect(find.text('AC55555555'), findsOneWidget);
    expect(find.text('9/11 · 燦坤'), findsOneWidget);
    await tester.tap(find.text('AD66666666'));
    await tester.pumpAndSettle();
    expect(find.text('AC55555555'), findsNothing);
    expect(frame.asked, ['show AD66666666']);
  });

  testWidgets('the draw to come leads to its period, the last there is', (
    tester,
  ) async {
    await show(
      tester,
      FakeBook([...autumnEntries, bought('BB00000001', month: 11, day: 8)]),
    );
    expect(find.text('1/25 開獎'), findsOneWidget);
    await tester.tap(find.text('下一期 · 1 張'));
    await tester.pumpAndSettle();
    expect(shownPeriod('2026 年 11 月到 12 月'), findsOneWidget);
    expect(find.text('還沒開獎'), findsOneWidget);
    expect(find.text('1/25 開獎 · 還有 34 天'), findsOneWidget);
    expect(find.text('下一期 · 1 張'), findsNothing);
    expect(find.text('中獎號碼'), findsNothing);
    await tester.tap(find.text('這期的 1 張'));
    await tester.pumpAndSettle();
    expect(find.text('BB00000001'), findsOneWidget);
  });

  testWidgets('its name picks a period of a year, none to come; one tap '
      'goes back to the last drawn', (tester) async {
    await show(tester, FakeBook(autumnEntries));
    Finder card(String months) => find.widgetWithText(PeriodCard, months);
    await openPeriods(tester);
    expect(tester.widget<PeriodCard>(card('9–10 月')).chosen, isTrue);
    await tester.tap(card('3–4 月'));
    await tester.pumpAndSettle();
    expect(shownPeriod('2026 年 3 月到 4 月'), findsOneWidget);
    // The year before: only its last period is still listed.
    await openPeriods(tester);
    await tester.tap(find.text('2025 年'));
    await tester.pumpAndSettle();
    expect(tester.widget<PeriodCard>(card('9–10 月')).onTap, isNull);
    expect(tester.widget<PeriodCard>(card('11–12 月')).onTap, isNotNull);
    // Put away, it stays where it was.
    await putAway(tester);
    expect(shownPeriod('2026 年 3 月到 4 月'), findsOneWidget);
    await tester.tap(find.text('回最新一期'));
    await tester.pumpAndSettle();
    expect(shownPeriod('2026 年 9 月到 10 月'), findsOneWidget);
  });

  testWidgets('a period none won says so, those checked a tap away', (
    tester,
  ) async {
    await show(tester, FakeBook([bought('AC55555555')]));
    expect(find.text('沒中'), findsOneWidget);
    expect(find.text('這期的 1 張'), findsOneWidget);
    expect(find.text('怎麼領'), findsNothing);
  });

  testWidgets('back as far as the ministry lists, or as numbers are kept', (
    tester,
  ) async {
    Future<int> steps() async {
      var steps = 0;
      while (true) {
        await turnPeriod(tester, -1);
        steps++;
        final shown = tester.widget<PeriodSwitch>(find.byType(PeriodSwitch));
        if (shown.onPrevious == null) return steps;
      }
    }

    await show(tester, FakeBook(const []));
    expect(await steps(), 5);
    expect(shownPeriod('2025 年 11 月到 12 月'), findsOneWidget);
    await turnPeriod(tester, 1);
    expect(shownPeriod('2026 年 1 月到 2 月'), findsOneWidget);

    var older = autumn;
    for (var i = 0; i < 7; i++) {
      older = older.previous;
    }
    await tester.pumpWidget(const SizedBox());
    await show(
      tester,
      FakeBook(
        const [],
        numbers: {autumn: autumnNumbers, older: autumnNumbers},
      ),
    );
    expect(await steps(), 7);
  });

  group('the numbers of the last draw', () {
    testWidgets('are looked for as the page opens when they are not here', (
      tester,
    ) async {
      final book = await show(tester, FakeBook(autumnEntries, numbers: {}));
      expect(book.asked, ['fetch']);
      expect(find.text('還沒有中獎號碼'), findsOneWidget);
      expect(find.text('財政部的檔案沒有這一期'), findsOneWidget);
      expect(find.text('這期的 4 張'), findsOneWidget);
      await tester.tap(find.text('重新下載'));
      expect(book.asked, ['fetch', 'fetch now']);

      book.fetching = true;
      book.changed();
      await tester.pump();
      expect(find.text('正在下載中獎號碼'), findsOneWidget);

      book.fetching = false;
      book.numbers[autumn] = autumnNumbers;
      book.changed();
      await tester.pump();
      expect(find.text('1,200'), findsOneWidget);
    });

    testWidgets('typed in: kept, held against, and still looked for', (
      tester,
    ) async {
      final book = await show(tester, FakeBook(autumnEntries, numbers: {}));
      await tester.tap(find.text('自己輸入'));
      await tester.pumpAndSettle();
      for (final (i, number) in const [
        '97606522',
        '76160702',
        '02096005',
        '28745017',
        '76740352',
      ].indexed) {
        await tester.enterText(find.byType(TextField).at(i), number);
      }
      await tester.tap(find.text('儲存'));
      await tester.pumpAndSettle();
      expect(book.asked, ['fetch', 'typed 2026-09']);
      expect(find.text('1,200'), findsOneWidget);
      await tester.tap(find.text('中獎號碼'));
      await tester.pumpAndSettle();
      expect(find.text('自己輸入的，之後會換成財政部的'), findsOneWidget);
      await putAway(tester);
      // They can be put right.
      await tester.tap(find.text('自己輸入'));
      await tester.pumpAndSettle();
      expect(find.text('97606522'), findsWidgets);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(book.asked, hasLength(2));

      await tester.pumpWidget(const SizedBox());
      await show(tester, book);
      expect(book.asked.last, 'fetch');
    });
  });

  testWidgets('an entry changed is held against the numbers again', (
    tester,
  ) async {
    final entries = [...autumnEntries];
    await show(tester, FakeBook(entries));
    entries.add(bought('AE28745017', day: 20));
    frame.changed();
    await tester.pump();
    expect(find.text('201,200'), findsOneWidget);
    await tester.tap(find.text('怎麼領'));
    await tester.pumpAndSettle();
    expect(find.text('三獎以上會先扣 20%'), findsOneWidget);
  });

  testWidgets('over its claim: what was won, with no more on how to', (
    tester,
  ) async {
    await show(
      tester,
      FakeBook(
        autumnEntries,
        day: DateTime.utc(2027, 3, 6),
        numbers: {autumn: autumnNumbers, autumn.next: autumnNumbers},
      ),
    );
    await turnPeriod(tester, -1);
    expect(find.text('已經過了領獎期限'), findsOneWidget);
    expect(find.text('怎麼領'), findsNothing);
  });
}
