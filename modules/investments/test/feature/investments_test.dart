import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/investments.dart';
import 'package:ledger_investments/src/feature/investments_page_book.dart';
import 'package:ledger_investments/src/feature/investments_returns.dart';
import 'package:ledger_investments/src/model/investments_book.dart';

import '../support/fake_investments.dart';

void main() {
  FakeInvestments held({
    Quotes? quotes,
    DateTime? quotedOn,
    bool hidden = false,
  }) => FakeInvestments(
    holdings: const [
      Holding(
        '2330',
        '台積電',
        shares: 1000,
        price: 600,
        cost: 500000,
        change: 5000,
      ),
      Holding(
        '0050',
        '元大台灣50',
        shares: 100,
        price: 150,
        cost: 14000,
        change: -100,
      ),
      Holding(
        '2317',
        '鴻海',
        shares: 0,
        price: 100,
        cost: 0,
        change: 0,
        realized: 3000,
      ),
      Holding('', '', shares: 10, price: 10, cost: 50, change: 0),
    ],
    entries: [
      trade(
        'b',
        EntryType.buy,
        DateTime.utc(2025, 10, 1),
        500000,
        shares: 1000,
      ),
      trade('d', EntryType.dividend, DateTime.utc(2026, 1, 15), 4000),
    ],
    quoted: {'2330', '0050'},
    etfs: {'0050'},
    paid: {(2026, 10): 1234},
    quotedOn: quotedOn,
    quotes: quotes,
    hidden: hidden,
  );

  Future<FakeFrame> open(WidgetTester tester, FakeInvestments book) async {
    final frame = FakeFrame(book);
    await onScreen(
      tester,
      InvestmentsPage(book: InvestmentsPageBook(book, frame), nav: frame),
    );
    return frame;
  }

  testWidgets('no holdings: an empty page that books the first buy', (
    tester,
  ) async {
    final book = FakeInvestments();
    final frame = await open(tester, book);
    expect(find.text('投資與股息'), findsOneWidget);
    expect(find.text('還沒有持股'), findsOneWidget);
    expect(find.text('連上網路後更新收盤價'), findsOneWidget);
    await tester.tap(find.text('記一筆買進'));
    expect(frame.asked, ['compose buy null null']);
    expect(find.byType(RefreshIndicator), findsNothing);
  });

  testWidgets('the holdings by kind, each opening its page', (tester) async {
    final quotes = FakeQuotes();
    final book = held(quotes: quotes, quotedOn: DateTime.utc(2026, 10, 8));
    final frame = await open(tester, book);
    expect(find.textContaining('個股 · 2'), findsOneWidget);
    expect(find.textContaining('ETF · 1'), findsOneWidget);
    expect(find.textContaining('已賣光 · 1'), findsOneWidget);
    expect(find.text('10/8 收盤 · 下拉更新'), findsOneWidget);
    expect(find.text('成本 514,050'), findsOneWidget);
    await tester.tap(find.text('台積電'));
    expect(frame.asked, ['open investments.holding 2330']);
    // Pulled down, the closes are fetched again.
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    expect(quotes.refreshed, [true]);
    quotes.busy = true;
    quotes.tell();
    await tester.pump();
    expect(find.text('更新收盤價中…'), findsOneWidget);
    quotes
      ..busy = false
      ..problem = '沒有連上，稍後再試'
      ..tell();
    await tester.pump();
    expect(find.text('沒有連上，稍後再試'), findsOneWidget);
  });

  testWidgets('股息: this month, in all, and what is expected', (tester) async {
    final book = held(hidden: true);
    await open(tester, book);
    await tester.tap(find.text('股息').first);
    await tester.pumpAndSettle();
    expect(find.text('10 月領到'), findsOneWidget);
    expect(find.text('累計'), findsOneWidget);
    expect(find.text('預計配息'), findsOneWidget);
    book.hidden = false;
    book.changes.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('1,234'), findsOneWidget);
    // A tap on the bars picks the month under it.
    final bars = find
        .descendant(
          of: find.byType(InvestReturns),
          matching: find.byType(GestureDetector),
        )
        .first;
    await tester.tapAt(tester.getTopLeft(bars) + const Offset(20, 20));
    await tester.pumpAndSettle();
  });

  testWidgets('股息: a page left open past a month\'s end moves on with it', (
    tester,
  ) async {
    final book = held()..today = DateTime.utc(2026, 10, 31);
    await open(tester, book);
    await tester.tap(find.text('股息').first);
    await tester.pumpAndSettle();
    expect(find.text('10 月領到'), findsOneWidget);
    book.today = DateTime.utc(2026, 11, 1);
    book.changes.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('11 月領到'), findsOneWidget);
    expect(find.text('10 月領到'), findsNothing);
  });

  testWidgets('at twice the text size the figures stand in a column', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, held());
    expect(find.text('未實現'), findsOneWidget);
  });
}
