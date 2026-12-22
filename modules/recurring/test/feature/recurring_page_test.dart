import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/feature/recurring_page.dart';
import 'package:shell/book.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

/// The figure under [label] of the three at the top.
FigureColumn figure(WidgetTester tester, String label) => tester
    .widget<FigureColumns>(find.byType(FigureColumns))
    .items
    .singleWhere((c) => c.label == label);

void main() {
  group('定期交易', () {
    testWidgets('its month, its three figures and its tabs, and the items '
        'with no rate named', (tester) async {
      big(tester);
      final book = await showMain(tester);
      expect(find.text('2026 年 10 月'), findsOneWidget);
      // 房租 12,000 is booked; Netflix 480, 雜誌 100, 有線電視 600 and 電話
      // 999 are not; the rest let go, income, without a rate or paused.
      final fixed = figure(tester, '本月固定支出');
      expect((fixed.value, fixed.sub), ('14,179', '5 筆'));
      final left = figure(tester, '還沒扣');
      expect((left.value, left.sub), ('2,179', '4 筆'));
      expect(left.color, AppColors.negative);
      // 144,000 + 11,988 + 7,200 + 5,760 + 1,200 + 3,300 (社團 11 times).
      final year = figure(tester, '一年下來');
      expect((year.value, year.sub), ('173,448', '平均每月 14,454'));
      expect(find.text('1 項沒有匯率，未計入'), findsOneWidget);
      expect(tester.widget<Segments>(find.byType(Segments)).labels, [
        '本月',
        '全部項目',
        '已暫停 1',
      ]);
      expect(book.watched, {
        BookTopic.entries,
        BookTopic.recurring,
        BookTopic.accounts,
        BookTopic.categories,
        BookTopic.market,
      });
      await tester.tap(find.text(Words.add));
      await tester.tap(find.byTooltip(Words.back));
      expect(book.asked, ['edit null', 'back']);
    });

    testWidgets('一年下來 opens 全部項目; a tab shows what it names', (tester) async {
      big(tester);
      await showMain(tester);
      expect(find.text('接下來 6 筆'), findsOneWidget);
      await tester.tap(find.text('173,448'));
      await tester.pumpAndSettle();
      expect(find.text('接下來 6 筆'), findsNothing);
      expect(find.text('7 項 · 本月合計 14,179'), findsOneWidget);
      await openTab(tester, '已暫停');
      expect(find.text('健身房'), findsOneWidget);
      await openTab(tester, '本月');
      expect(find.text('接下來 6 筆'), findsOneWidget);
    });

    testWidgets('another month: its own figures, and the way back', (
      tester,
    ) async {
      big(tester);
      await showMain(tester);
      await step(tester, Words.nextMonth);
      expect(find.text('2026 年 11 月'), findsOneWidget);
      // The 社團 too, let go in October only.
      final fixed = figure(tester, '固定支出');
      expect((fixed.value, fixed.sub), ('14,479', '11 月 · 6 筆'));
      expect(figure(tester, '還沒扣').value, '14,479');
      expect(find.text('接下來 8 筆'), findsOneWidget);
      // The tab goes by the month's name, and the lists count it.
      await openTab(tester, '全部項目');
      expect(find.text('7 項 · 11 月合計 14,479'), findsOneWidget);
      await openTab(tester, '11 月');
      await tester.tap(find.text('回到今天'));
      await tester.pumpAndSettle();
      expect(find.text('2026 年 10 月'), findsOneWidget);
      expect(find.text('回到今天'), findsNothing);
    });

    testWidgets('before anything is added: an invitation to add the first', (
      tester,
    ) async {
      big(tester);
      final book = await showMain(tester, FakeBook([]));
      expect(find.text('房租、訂閱、薪水這些固定的，\n記一次就會每期提醒'), findsOneWidget);
      expect(find.byType(Segments), findsNothing);
      await tester.tap(find.text('新增固定交易'));
      expect(book.asked, ['edit null']);
    });

    testWidgets('its figures in dots, and said as hidden, while amounts are '
        'hidden', (tester) async {
      big(tester);
      await showMain(tester, planned()..hidden = true);
      final fixed = figure(tester, '本月固定支出');
      expect((fixed.value, fixed.spoken), ('••••', '金額已隱藏'));
      expect(find.textContaining(RegExp(r'\d,\d{3}')), findsNothing);
    });

    testWidgets('＋ alone with large text, still named 新增', (tester) async {
      big(tester);
      final book = planned();
      await tester.pumpWidget(
        onPhone(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: RecurringPage(scope: book.scope()),
          ),
        ),
      );
      expect(find.text(Words.add), findsNothing);
      await tester.tap(find.byTooltip(Words.add));
      expect(book.asked, ['edit null']);
    });

    testWidgets('on the dark theme too', (tester) async {
      big(tester);
      Shade.dark = true;
      addTearDown(() => Shade.dark = false);
      await showMain(tester);
      expect(find.text('有線電視'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('R87-3: a rate that arrives redraws the sums at it', (
    tester,
  ) async {
    big(tester);
    final nf = Recurring(
      id: 'nf',
      name: 'Netflix',
      amount: 1000,
      day: 25,
      account: 'usd',
      category: 'fun',
      start: DateTime.utc(2026, 1, 25),
    );
    // US$10.00 at 32, then at 40.
    final worths = {'nf': 320};
    final book = await showMain(tester, FakeBook([nf], worths: worths));
    expect(figure(tester, '還沒扣').value, '320');
    expect(figure(tester, '一年下來').value, '3,840');
    worths['nf'] = 400;
    book.changes.notifyListeners();
    await tester.pump();
    expect(figure(tester, '本月固定支出').value, '400');
    expect(figure(tester, '還沒扣').value, '400');
    expect(figure(tester, '一年下來').value, '4,800');
  });

  testWidgets('R90-5: a month of another year says its year', (tester) async {
    big(tester);
    await showMain(tester);
    await step(tester, Words.previousMonth, 12);
    expect(find.text('2025 年 10 月'), findsWidgets);
    expect(figure(tester, '固定支出').sub, '2025 年 10 月 · 0 筆');
    await tester.tap(find.text('回到今天'));
    await tester.pumpAndSettle();
    await step(tester, Words.nextMonth, 3);
    expect(find.text('2027 年 1 月'), findsWidgets);
    expect(figure(tester, '固定支出').sub, startsWith('2027 年 1 月 · '));
  });
}
