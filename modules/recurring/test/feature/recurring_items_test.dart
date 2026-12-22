import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/feature/recurring_page.dart';
import 'package:ledger_recurring/src/feature/recurring_rows.dart';
import 'package:shell/book.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

/// The names of the rows, from the top.
List<String> names(WidgetTester tester) => [
  for (final row in tester.widgetList<RecurringRow>(find.byType(RecurringRow)))
    row.item.name,
];

void main() {
  group('全部項目', () {
    testWidgets('each side with how many and its month, spending the '
        'dearest first; a tap opens the item', (tester) async {
      big(tester);
      final book = await showMain(tester, null, RecurringTab.items);
      // Spending running this month: 480 + 100 + 600 + 999, rent 12,000
      // and the 社團 let go; the yen item counts nothing.
      expect(find.text('7 項 · 本月合計 14,179'), findsOneWidget);
      expect(find.text('1 項 · 本月合計 50,000'), findsOneWidget);
      expect(names(tester), [
        '房租',
        '電話',
        '有線電視',
        'Netflix',
        '社團',
        '雜誌',
        // No rate to count it by: last.
        '日本會員',
        '薪水',
      ]);
      await tester.tap(find.text('房租'));
      expect(book.asked, ['edit rent']);
    });

    testWidgets('what each costs a year, a month where it is not the amount '
        'already, and its share (R83-1: 每月 one rule)', (tester) async {
      big(tester);
      final insurance = Recurring(
        id: 'ins',
        name: '保險',
        amount: 6000,
        day: 1,
        unit: RepeatUnit.year,
        account: 'bank',
        category: 'ins',
        start: DateTime.utc(2025, 3, 1),
      );
      await showMain(
        tester,
        FakeBook([rent, insurance, yen, pay], unrated: {'yen'}),
        RecurringTab.items,
      );
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp('一年 144,000 元，佔 96%')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('一年 6,000 元，每月 500 元，佔 4%')),
        findsOneWidget,
      );
      expect(find.text('每月 500 ·'), findsOneWidget);
      semantics.dispose();
      // Not for the item with no rate, nor for income.
      expect(find.textContaining('一年 '), findsNWidgets(2));
    });

    testWidgets('R87-2: follows the book: an item edited from its row, a '
        'rate that arrives, 隱藏金額', (tester) async {
      big(tester);
      final gym = Recurring(
        id: 'gym',
        name: '健身房',
        amount: 800,
        day: 3,
        account: 'bank',
        category: 'gym',
        start: DateTime.utc(2026, 1, 3),
      );
      final nf = Recurring(
        id: 'nf',
        name: 'Netflix',
        amount: 1000,
        day: 9,
        account: 'usd',
        category: 'fun',
        start: DateTime.utc(2026, 1, 9),
      );
      final worths = {'nf': 320};
      final book = FakeBook([gym, nf], worths: worths);
      await showMain(tester, book, RecurringTab.items);
      expect(book.watched, contains(BookTopic.market));
      expect(find.textContaining('一年 9,600'), findsOneWidget);
      expect(find.textContaining('一年 3,840'), findsOneWidget);
      // The app's form saves 1,000 a month for the gym.
      await tester.tap(find.text('健身房'));
      expect(book.asked, ['edit gym']);
      book.items = [gym.copyWith(amount: 1000), nf];
      book.changes.notifyListeners();
      await tester.pump();
      expect(find.textContaining('一年 12,000'), findsOneWidget);
      expect(find.textContaining('一年 9,600'), findsNothing);
      // US$10.00 at 40 rather than 32.
      worths['nf'] = 400;
      book.changes.notifyListeners();
      await tester.pump();
      expect(find.textContaining('一年 4,800'), findsOneWidget);
      book.hidden = true;
      book.changes.notifyListeners();
      await tester.pump();
      expect(find.textContaining('一年 12,000'), findsNothing);
      expect(find.textContaining('一年 ••••'), findsNWidgets(2));
    });

    testWidgets('only an item waiting for a rate: it is listed, and said '
        'not to count (R83-4)', (tester) async {
      big(tester);
      await showMain(
        tester,
        FakeBook([yen], unrated: {'yen'}),
        RecurringTab.items,
      );
      expect(find.text('1 項沒有匯率，未計入'), findsOneWidget);
      expect(names(tester), ['日本會員']);
    });

    testWidgets('none running, only paused ones', (tester) async {
      big(tester);
      await showMain(tester, FakeBook([gym]), RecurringTab.items);
      expect(find.text('沒有進行中的項目'), findsOneWidget);
    });
  });

  group('已暫停', () {
    testWidgets('what pausing means, and each paused item with 恢復', (
      tester,
    ) async {
      big(tester);
      final book = await showMain(tester, null, RecurringTab.paused);
      expect(find.text('暫停的項目不會列在本月，也不算進固定支出'), findsOneWidget);
      expect(names(tester), ['健身房']);
      await tester.tap(find.text('健身房'));
      await tester.tap(find.text(Words.unarchive));
      await tester.pumpAndSettle();
      expect(book.asked, ['edit gym', 'resume gym']);
      expect(find.text('沒有暫停的項目'), findsOneWidget);
      // The tab counts none any more.
      expect(find.text('已暫停'), findsOneWidget);
    });
  });
}
