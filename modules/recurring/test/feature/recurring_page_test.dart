import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shell/book.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

void main() {
  group('定期交易', () {
    testWidgets('opens on the next day with something to book, with what '
        'the day comes to', (tester) async {
      big(tester);
      final book = await showMain(tester);
      expect(find.text('10 月'), findsOneWidget);
      expect(find.text('10/20 週二'), findsOneWidget);
      expect(find.text(Words.today), findsOneWidget);
      expect(find.text('有線電視'), findsOneWidget);
      expect(book.watched, {
        BookTopic.entries,
        BookTopic.recurring,
        BookTopic.accounts,
        BookTopic.categories,
      });
      await tapDay(tester, 25);
      expect(find.text('5 天後 · 合計 50,999'), findsOneWidget);
      expect(find.text('銀行 · 5 天後'), findsNWidgets(2));
    });

    testWidgets('the cells: what is still to come, a year of fixed spending '
        'and what is paused, and the items with no rate named', (tester) async {
      big(tester);
      final book = await showMain(tester);
      // Netflix 480, 雜誌 100, 有線電視 600, 電話 999; the rest booked, let
      // go, income, without a rate or paused.
      expect(find.text('還沒扣'), findsOneWidget);
      expect(find.text('2,179'), findsOneWidget);
      expect(find.text('1 項沒有匯率，未計入'), findsOneWidget);
      await tester.tap(find.text('固定支出/年 ›'));
      await tester.tap(find.text('已暫停 ›'));
      await tester.tap(find.byTooltip('管理'));
      await tester.tap(find.byTooltip(Words.add).first);
      await tester.tap(find.byTooltip(Words.back).first);
      await tester.pumpAndSettle();
      expect(book.asked, [
        'open recurring.subscriptions',
        'open recurring.paused',
        'open recurring.manage',
        'edit null null',
        'back',
      ]);
    });

    testWidgets('another month: its sums and the way back to today', (
      tester,
    ) async {
      big(tester);
      await showMain(tester);
      await tester.tap(find.byTooltip(Words.nextMonth));
      await tester.pumpAndSettle();
      expect(find.text('11 月'), findsOneWidget);
      expect(find.text('11 月要扣'), findsOneWidget);
      expect(find.text('11/1 週日'), findsOneWidget);
      await tester.tap(find.text('回到今天'));
      await tester.pumpAndSettle();
      expect(find.text('10 月'), findsOneWidget);
      await tester.tap(find.byTooltip(Words.previousMonth));
      await tester.pumpAndSettle();
      expect(find.text('9 月'), findsOneWidget);
      expect(find.text('回到今天'), findsOneWidget);
    });

    testWidgets('before anything is added: an invitation to add the first', (
      tester,
    ) async {
      big(tester);
      final book = await showMain(tester, FakeBook([]));
      expect(find.text('房租、訂閱、薪水這些固定的，\n記一次就會每期提醒'), findsOneWidget);
      await tester.tap(find.text('新增固定交易'));
      expect(book.asked, ['edit null null']);
    });
  });
}
