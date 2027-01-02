import 'package:design/design_system.dart' show Pill;
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart' show ScaffoldMessenger;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/holding_price.dart';

import '../support/fake_investments.dart';

void main() {
  FakeInvestments book({
    int change = 3000,
    bool quoted = true,
    bool hidden = false,
    FakeQuotes? quotes,
    DateTime? closed,
    Map<String, DateTime> typed = const {},
    Map<String, DateTime> older = const {},
  }) => FakeInvestments(
    holdings: [
      Holding(
        '2330',
        '台積電',
        shares: 900,
        price: 600,
        cost: 450000,
        change: change,
      ),
    ],
    quoted: {if (quoted) '2330'},
    quotedOn: closed ?? DateTime.utc(2026, 10, 8),
    typedDays: typed,
    olderDays: older,
    quotes: quotes,
    hidden: hidden,
  );

  Future<void> open(WidgetTester tester, FakeInvestments book) => onScreen(
    tester,
    HoldingPrice(
      book: pageBook(book),
      held: book.holdings.single,
      quoted: book.quoted.isNotEmpty,
    ),
  );

  /// Presses [keys] on the number keys, then 完成.
  Future<void> type(WidgetTester tester, String keys) async {
    for (final key in [...keys.split(''), Words.done]) {
      await tester.tap(find.byKey(Keys.pad(key)));
      await tester.pumpAndSettle();
    }
  }

  group('a price typed by hand (the third layer)', () {
    testWidgets('a holding with no close offers to type one, and keeps '
        'what is typed', (tester) async {
      final quotes = FakeQuotes();
      await open(tester, book(quoted: false, quotes: quotes));
      expect(find.text('尚無收盤價，以成本估算'), findsOneWidget);
      await tester.tap(find.text('輸入股價'));
      await tester.pumpAndSettle();
      await type(tester, '1085.5');
      expect(quotes.typed, [('2330', 1085.5)]);
    });

    testWidgets('an ETF quoted in a foreign currency says why it has no '
        'close, and asks for a price in NT\$', (tester) async {
      await open(
        tester,
        FakeInvestments(
          holdings: const [
            Holding(
              '00668K',
              '00668K',
              shares: 1000,
              price: 604.9,
              cost: 604900,
              change: 0,
            ),
          ],
          foreign: const {'00668K'},
          quotes: FakeQuotes(),
        ),
      );
      expect(find.text('以外幣交易，不抓股價，以成本估算'), findsOneWidget);
      expect(find.text('尚無收盤價，以成本估算'), findsNothing);
      await tester.tap(find.text('輸入股價'));
      await tester.pumpAndSettle();
      expect(find.text('輸入換算成新台幣的價格，之後不會自動更新'), findsOneWidget);
    });

    testWidgets('what is not a price is not kept', (tester) async {
      final quotes = FakeQuotes();
      await open(tester, book(quoted: false, quotes: quotes));
      for (final bad in ['0', '0.00', '']) {
        await tester.tap(find.text('輸入股價'));
        await tester.pumpAndSettle();
        await type(tester, bad);
        expect(find.text('請輸入大於 0 的價格'), findsOneWidget, reason: bad);
        ScaffoldMessenger.of(tester.element(find.byType(HoldingPrice)))
            .removeCurrentSnackBar();
        await tester.pumpAndSettle();
      }
      expect(quotes.typed, isEmpty);
    });

    testWidgets('a typed price says so, with its day, and no move', (
      tester,
    ) async {
      await open(
        tester,
        book(quotes: FakeQuotes(), typed: {'2330': DateTime.utc(2026, 10, 9)}),
      );
      expect(find.text('現價 · 手動 · 10/9'), findsOneWidget);
      expect(find.textContaining('收盤 '), findsNothing);
      expect(find.text('輸入股價'), findsOneWidget);
      expect(find.byType(Pill), findsNothing);
    });

    testWidgets('a quoted close offers no typing; nor does a book that '
        'fetches none', (tester) async {
      await open(tester, book(quotes: FakeQuotes()));
      expect(find.text('輸入股價'), findsNothing);
      await open(tester, book(quoted: false));
      expect(find.text('輸入股價'), findsNothing);
    });
  });

  testWidgets("the day's move of a share on its pill, red up and green down, "
      'said in words; 今天 only when the close is today\'s', (tester) async {
    final semantics = tester.ensureSemantics();
    Pill pill() => tester.widget<Pill>(find.byType(Pill));
    // 3,000 on 900 shares: 3.33 each, of the 537,000 they were worth.
    await open(tester, book());
    expect(pill().text, '▲\u00A03.33 · +0.6%');
    expect(pill().color, AppColors.rise);
    expect(
      find.bySemanticsLabel(RegExp(r'漲 3\.33 · \+0\.6%$')),
      findsOneWidget,
    );
    await open(tester, book(change: -3000));
    expect(pill().text, '▼\u00A03.33 · −0.6%');
    expect(pill().color, AppColors.fall);
    expect(find.bySemanticsLabel(RegExp(r'跌 3\.33 · −0\.6%$')), findsOneWidget);
    await open(tester, book(change: 0));
    expect(pill().text, '0.00 · 0.0%');
    await open(tester, book(closed: DateTime.utc(2026, 10, 9)));
    expect(pill().text, '今天 ▲\u00A03.33 · +0.6%');
    // Hidden, the sizes alone: no arrow, sign, colour nor 漲 and 跌.
    for (final change in [3000, -3000]) {
      await open(tester, book(change: change, hidden: true));
      expect(pill().text, startsWith('3.33 · 0.6%'));
      expect(pill().color, AppColors.ink);
      expect(find.bySemanticsLabel(RegExp('[漲跌]')), findsNothing);
    }
    semantics.dispose();
  });

  testWidgets('a close older than the latest day says its own day, and no '
      'move of the latest', (tester) async {
    await open(
      tester,
      book(change: 0, older: {'2330': DateTime.utc(2026, 9, 26)}),
    );
    expect(find.text('現價 · 9/26 收盤'), findsOneWidget);
    expect(find.byType(Pill), findsNothing);
  });

  testWidgets("the change's day: 今天, the day itself, or none", (tester) async {
    for (final (closed, word) in [
      (DateTime.utc(2026, 10, 9), '今天'),
      (DateTime.utc(2026, 10, 8), '10/8'),
    ]) {
      expect(closeDayWord(pageBook(book(closed: closed))), word);
    }
    expect(closeDayWord(pageBook(FakeInvestments())), isNull);
  });
}
