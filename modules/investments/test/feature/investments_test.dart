import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/investments.dart';
import 'package:ledger_investments/src/feature/investments_hero.dart';
import 'package:ledger_investments/src/feature/investments_page_book.dart';
import 'package:ledger_investments/src/feature/share_ring.dart';
import 'package:ledger_investments/src/feature/stock_card.dart';
import 'package:ledger_investments/src/model/investments_book.dart';

import '../support/fake_investments.dart';

void main() {
  FakeInvestments held({
    Quotes? quotes,
    DateTime? quotedOn,
    bool hidden = false,
    ShortNamesKept? names,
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
    shortNames: names,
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
    expect(find.text('投資'), findsOneWidget);
    expect(find.text('還沒有持股'), findsOneWidget);
    expect(find.textContaining('成本'), findsNothing);
    expect(find.text('連上網路後更新收盤價'), findsOneWidget);
    expect(find.byType(InvestHero), findsNothing);
    await tester.tap(find.text('記一筆買進'));
    expect(frame.asked, ['compose buy null null']);
    expect(find.byType(RefreshIndicator), findsNothing);
  });

  testWidgets('the holdings by kind, each opening its page', (tester) async {
    final semantics = tester.ensureSemantics();
    final quotes = FakeQuotes();
    final book = held(quotes: quotes, quotedOn: DateTime.utc(2026, 10, 8));
    final frame = await open(tester, book);
    // The ETFs first, then the shares, and those sold out apart.
    expect(
      [
        for (final group in tester.widgetList<StockGroup>(
          find.byType(StockGroup),
        ))
          '${group.name} ${[for (final h in group.stocks) h.code]}',
      ],
      ['ETF [0050]', '個股 [2330, ]', '已賣光 [2317]'],
    );
    for (final heading in ['ETF · 1 檔', '個股 · 2 檔', '已賣光 · 1 檔']) {
      expect(find.semantics.byLabel(heading), findsOne);
    }
    expect(find.text('10/8 收盤 · 下拉更新'), findsOneWidget);
    expect(find.text('成本 514,050'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('2330')));
    expect(frame.asked, ['open investments.holding 2330']);
    // Pulled down, the closes are fetched again.
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    expect(quotes.refreshed, [true]);
    // So does a tap on the closes' day, for who cannot pull.
    await tester.tap(find.text('10/8 收盤 · 下拉更新'));
    expect(quotes.refreshed, [true, true]);
    quotes.busy = true;
    quotes.tell();
    await tester.pump();
    expect(find.text('更新收盤價中…'), findsOneWidget);
    await tester.tap(find.text('更新收盤價中…'));
    expect(quotes.refreshed, [true, true]);
    quotes
      ..busy = false
      ..problem = '沒有連上，稍後再試'
      ..tell();
    await tester.pump();
    expect(find.text('沒有連上，稍後再試'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('股息: this month, in all, and what is expected', (tester) async {
    final book = held(hidden: true);
    await open(tester, book);
    await tester.tap(find.text('股息').first);
    await tester.pumpAndSettle();
    expect(find.byType(StockGroup), findsNothing);
    expect(find.text('本月 ••••'), findsOneWidget);
    expect(find.text('累計已領'), findsOneWidget);
    expect(find.text('一年預估配息'), findsOneWidget);
    book.hidden = false;
    book.changes.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('本月 1,234'), findsOneWidget);
  });

  testWidgets('股息: a page left open past a month\'s end moves on with it', (
    tester,
  ) async {
    final book = held()..today = DateTime.utc(2026, 10, 31);
    await open(tester, book);
    await tester.tap(find.text('股息').first);
    await tester.pumpAndSettle();
    expect(find.text('本月 1,234'), findsOneWidget);
    book.today = DateTime.utc(2026, 11, 1);
    book.changes.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('本月 0'), findsOneWidget);
  });

  testWidgets('at twice the text size the figures stand in a column', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, held());
    expect(find.text('未實現'), findsOneWidget);
    // One card to a row.
    expect(
      tester.getRect(find.byType(StockCard).first).width,
      greaterThan(300),
    );
  });

  testWidgets('the ring\'s others show every holding, from 股息 too', (
    tester,
  ) async {
    final book = FakeInvestments(
      holdings: [
        for (var i = 1; i <= 20; i++)
          Holding('$i', '第$i檔', shares: 1, price: 9, cost: 1, change: 0),
      ],
    );
    final frame = FakeFrame(book);
    await onScreen(
      tester,
      InvestmentsPage(book: InvestmentsPageBook(book, frame), nav: frame),
      height: 700,
    );
    await tester.tap(find.text('股息'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ShareKey));
    await tester.pumpAndSettle();
    expect(find.byType(StockGroup), findsOneWidget);
    // The two tabs came up to the top of the page.
    expect(tester.getTopLeft(find.text('持股')).dy, lessThan(120));
  });

  group('a short name', () {
    /// The page over [names], its 台積電 pressed long.
    Future<void> press(WidgetTester tester, FakeShortNames names) async {
      await open(tester, held(names: names));
      await tester.longPress(find.byKey(const ValueKey('2330')));
      await tester.pumpAndSettle();
      expect(find.text('改簡稱'), findsWidgets);
    }

    Future<void> type(WidgetTester tester, String name) async {
      await tester.enterText(find.byType(TextField), name);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    testWidgets('is given on a long press and shown at once, no longer than '
        'a card is wide', (tester) async {
      final names = FakeShortNames();
      await press(tester, names);
      await type(tester, '護國神山');
      expect(names.names, {'2330': '護國神山'});
      expect(find.text('護國神山'), findsWidgets);
      await press(tester, names);
      await type(tester, '一二三四五六七八九十一二三四');
      expect(names.names, {'2330': '一二三四五六七八九十一二'});
    });

    testWidgets('typed back as it was is the stock\'s own again', (
      tester,
    ) async {
      final names = FakeShortNames({'2330': '護國神山', '0050': '大盤'});
      await press(tester, names);
      await type(tester, '台積電');
      expect(names.names, {'0050': '大盤'});
      // An ETF's own is the short one; its whole name is a name given.
      Future<void> etf(String name) async {
        await tester.longPress(find.byKey(const ValueKey('0050')));
        await tester.pumpAndSettle();
        await type(tester, name);
      }

      await etf('元大台灣50');
      expect(names.names, {'0050': '元大台灣50'});
      await etf('台灣50');
      expect(names.names, isEmpty);
    });

    testWidgets('is given from 改簡稱 under the list, for who cannot press '
        'long', (tester) async {
      final names = FakeShortNames();
      await open(tester, held(names: names));
      await tester.tap(find.text('改簡稱'));
      await tester.pumpAndSettle();
      expect(find.text('改哪一檔的簡稱？'), findsOneWidget);
      await tester.tap(find.text('0050 · 元大台灣50'));
      await tester.pumpAndSettle();
      await type(tester, '大盤');
      expect(names.names, {'0050': '大盤'});
    });

    testWidgets('cannot be given where none is kept', (tester) async {
      await open(tester, held());
      expect(find.text('改簡稱'), findsNothing);
      await tester.longPress(find.byKey(const ValueKey('2330')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });
  });
}
