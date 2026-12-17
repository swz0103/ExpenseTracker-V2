import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/feature/recurring_lists.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:shell/book.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

void main() {
  group('管理固定項目', () {
    testWidgets('each side with how many and its month', (tester) async {
      big(tester);
      final book = planned();
      await tester.pumpWidget(onPhone(RecurringManage(scope: book.scope())));
      expect(book.watched, contains(BookTopic.market));
      // Spending running this month: 480 + 100 + 600 + 999, rent 12,000
      // and the 社團 let go; the yen item counts nothing.
      expect(find.text('7 項 · 本月合計 14,179'), findsOneWidget);
      expect(find.text('1 項 · 本月合計 50,000'), findsOneWidget);
      await tester.tap(find.text('房租'));
      await tester.tap(find.byTooltip(Words.add));
      expect(book.asked, ['edit rent null', 'edit null null']);
    });
  });

  group('訂閱與固定支出', () {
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
      await tester.pumpWidget(
        onPhone(RecurringSubscriptions(scope: book.scope())),
      );
      expect(book.watched, contains(BookTopic.market));
      expect(find.textContaining('一年 9,600'), findsOneWidget);
      expect(find.textContaining('一年 3,840'), findsOneWidget);
      // The app's form saves 1,000 a month for the gym.
      await tester.tap(find.text('健身房'));
      expect(book.asked, ['edit gym null']);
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

    testWidgets('a year and a month, each item\'s share (R83-1: 每月 one '
        'rule), and the items waiting for a rate', (tester) async {
      big(tester);
      final book = planned();
      await tester.pumpWidget(
        onPhone(RecurringSubscriptions(scope: book.scope())),
      );
      expect(find.text('訂閱與固定支出'), findsOneWidget);
      expect(find.text('一年下來'), findsOneWidget);
      // 144,000 + 11,988 + 7,200 + 5,760 + 1,200 + 3,300 (社團 11 times).
      expect(find.text('173,448'), findsOneWidget);
      expect(find.text('平均每月 14,454'), findsOneWidget);
      expect(find.text('1 項沒有匯率，未計入'), findsOneWidget);
      expect(
        find.textContaining('一年 144,000 · 每月 12,000 · 佔 83%'),
        findsOneWidget,
      );
      await tester.tap(find.text('電話'));
      expect(book.asked, ['edit phone null']);
    });

    testWidgets('only an item waiting for a rate: said, not 還沒有固定支出 '
        '(R83-4)', (tester) async {
      big(tester);
      await tester.pumpWidget(
        onPhone(
          RecurringSubscriptions(
            scope: FakeBook([yen], unrated: {'yen'}).scope(),
          ),
        ),
      );
      expect(find.text('1 項沒有匯率，未計入'), findsOneWidget);
      expect(find.text('還沒有固定支出'), findsNothing);
      await tester.pumpWidget(
        onPhone(RecurringSubscriptions(scope: FakeBook([pay]).scope())),
      );
      expect(find.text('還沒有固定支出'), findsOneWidget);
    });
  });

  group('已暫停', () {
    testWidgets('what pausing means, and each paused item with 恢復', (
      tester,
    ) async {
      big(tester);
      final book = planned();
      await tester.pumpWidget(onPhone(RecurringPaused(scope: book.scope())));
      expect(find.text('暫停的項目不會出現在月曆上，也不算進每月固定支出'), findsOneWidget);
      await tester.tap(find.text('健身房'));
      await tester.tap(find.text(Words.unarchive));
      await tester.pumpAndSettle();
      expect(book.asked, ['edit gym null', 'resume gym']);
      expect(find.text('沒有暫停的項目'), findsOneWidget);
      await tester.tap(find.byTooltip(Words.back));
      expect(book.asked.last, 'back');
    });
  });
}
