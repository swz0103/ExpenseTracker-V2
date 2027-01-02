import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show EntryType;
import 'package:ledger_investments/src/feature/investments_hero.dart';
import 'package:ledger_investments/src/feature/share_ring.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart';

void main() {
  testWidgets('the market value, what is not realised, and no rate '
      'without trades', (tester) async {
    final book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 100, price: 600, cost: 50000, change: 0),
      ],
      quotedOn: DateTime.utc(2026, 10, 8),
    );
    await onScreen(tester, InvestHero(book: pageBook(book), onOthers: () {}));
    expect(find.text('市值'), findsOneWidget);
    expect(find.text('60,000'), findsOneWidget);
    expect(find.text('+10,000'), findsOneWidget);
    expect(find.text('資料不足'), findsOneWidget);
  });

  testWidgets('shares bought this month say the time is too short for a '
      'yearly rate, not that something is missing', (tester) async {
    final book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 1, price: 1100, cost: 1000, change: 0),
      ],
      entries: [
        trade('b', EntryType.buy, DateTime.utc(2026, 10, 2), 1000, shares: 1),
      ],
      day: DateTime.utc(2026, 10, 9),
    );
    await onScreen(tester, InvestHero(book: pageBook(book), onOthers: () {}));
    expect(find.text('期間太短'), findsOneWidget);
    expect(find.text('資料不足'), findsNothing);
  });

  testWidgets('the day\'s move is a share of the stocks it is of, and the '
      'others are said to be late', (tester) async {
    final book = FakeInvestments(
      holdings: const [
        // Down 8 a share to 1,000: 8,000 of 1,008,000.
        Holding(
          '2330',
          '台積電',
          shares: 1000,
          price: 1000,
          cost: 900000,
          change: -8000,
        ),
        Holding('0050', '台灣50', shares: 9000, price: 100, cost: 1, change: 0),
      ],
      quotedOn: DateTime.utc(2026, 10, 8),
      olderDays: {'0050': DateTime.utc(2026, 10, 7)},
    );
    await onScreen(tester, InvestHero(book: pageBook(book), onOthers: () {}));
    expect(find.textContaining('−8,000 · −0.8%'), findsOneWidget);
    expect(find.text('1 檔尚未更新'), findsOneWidget);
  });

  testWidgets('with no move told of any stock, the day has a dash, not 0', (
    tester,
  ) async {
    final book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 10, price: 2110, cost: 1, change: 0),
      ],
      quotedOn: DateTime.utc(2026, 10, 8),
      untold: const {'2330'},
    );
    await onScreen(tester, InvestHero(book: pageBook(book), onOthers: () {}));
    expect(find.text('10/8 —'), findsOneWidget);
  });

  testWidgets('a stock held from before the book began leaves 年化 to the '
      'rest, and says so', (tester) async {
    final book = FakeInvestments(
      day: DateTime.utc(2026, 10, 9),
      holdings: const [
        Holding('2330', '台積電', shares: 1, price: 1, cost: 1, change: 0),
        Holding('0056', '高股息', shares: 1000, price: 33, cost: 30000, change: 0),
      ],
      entries: [
        trade('s', EntryType.sell, DateTime.utc(2026, 2), 200, shares: 1),
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 10, 9),
          30000,
          code: '0056',
          shares: 1000,
        ),
      ],
      started: {'2330'},
    );
    await onScreen(tester, InvestHero(book: pageBook(book), onOthers: () {}));
    expect(find.text('資料不足'), findsNothing);
    expect(find.text('不含期初持股'), findsOneWidget);
  });

  testWidgets('a stock bought on a day not remembered leaves 年化 to the '
      'rest, and says so', (tester) async {
    final book = FakeInvestments(
      holdings: const [
        Holding('0050', '台灣50', shares: 1, price: 60, cost: 50, change: 0),
        Holding('0056', '高股息', shares: 1000, price: 33, cost: 30000, change: 0),
      ],
      entries: [
        past('u', shares: 1, amount: 50),
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 10, 9),
          30000,
          code: '0056',
          shares: 1000,
        ),
      ],
    );
    await onScreen(tester, InvestHero(book: pageBook(book), onOthers: () {}));
    expect(find.text('不含日期不明'), findsOneWidget);
  });

  /// [count] stocks, the first worth the most.
  FakeInvestments many(int count, {bool hidden = false}) => FakeInvestments(
    holdings: [
      for (var i = 1; i <= count; i++)
        Holding(
          '$i',
          '第$i檔',
          shares: 1,
          price: 1000.0 - i,
          cost: 900,
          change: 10,
        ),
    ],
    quotedOn: DateTime.utc(2026, 10, 8),
    hidden: hidden,
  );

  testWidgets('the ring with the worth in it and the key beside it; more '
      'than five stocks, the others together', (tester) async {
    var asked = 0;
    await onScreen(
      tester,
      InvestHero(book: pageBook(many(7)), onOthers: () => asked++),
    );
    final ring = tester.getRect(find.byType(ShareRing));
    final key = tester.getRect(find.byType(ShareKey));
    expect(key.left, greaterThan(ring.right));
    expect(
      find.descendant(of: find.byType(ShareRing), matching: find.text('市值')),
      findsOneWidget,
    );
    expect(find.text('其他 3 檔'), findsOneWidget);
    await tester.tap(find.text('其他 3 檔'));
    expect(asked, 1);
  });

  testWidgets('with large text the worth stands over the ring, and the key '
      'under it', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await onScreen(
      tester,
      InvestHero(book: pageBook(many(3)), onOthers: () {}),
    );
    final ring = tester.getRect(find.byType(ShareRing));
    expect(tester.getRect(find.text('市值')).bottom, lessThan(ring.top));
    expect(tester.getRect(find.byType(ShareKey)).top, greaterThan(ring.bottom));
  });

  testWidgets('nothing held: the worth with no ring, and what was sold', (
    tester,
  ) async {
    final book = FakeInvestments(
      holdings: const [
        Holding(
          '2330',
          '台積電',
          shares: 0,
          price: 100,
          cost: 0,
          change: 0,
          realized: -2000,
        ),
      ],
    );
    await onScreen(tester, InvestHero(book: pageBook(book), onOthers: () {}));
    expect(find.byType(ShareRing), findsNothing);
    expect(find.text('−2,000'), findsOneWidget);
  });

  testWidgets('the figures are read with their way in words, and hidden as '
      '金額已隱藏', (tester) async {
    final semantics = tester.ensureSemantics();
    List<String> said() => [
      for (final node
          in find.semantics.byPredicate((n) => n.label.isNotEmpty).evaluate())
        node.label,
    ];
    await onScreen(
      tester,
      InvestHero(book: pageBook(many(1)), onOthers: () {}),
    );
    expect(said(), contains(startsWith('市值\n999 元')));
    expect(said().join('|'), contains('未實現\n賺 99 元'));
    await onScreen(
      tester,
      InvestHero(book: pageBook(many(1, hidden: true)), onOthers: () {}),
    );
    expect(said().join('|'), contains('未實現\n金額已隱藏'));
    expect(said().join('|'), isNot(contains('•')));
    semantics.dispose();
  });
}
