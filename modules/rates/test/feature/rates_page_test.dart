import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';
import 'package:ledger_rates/src/feature/place_card.dart';
import 'package:ledger_rates/src/feature/rates_page.dart';

import '../support/screen.dart';

void main() {
  Future<FakeFrame> open(
    WidgetTester tester,
    FakeBook book, {
    String? id,
    int? typed,
    bool settle = true,
  }) async {
    final frame = FakeFrame();
    await onScreen(
      tester,
      RatesPage(
        scope: scopeOf(book, frame: frame, id: id, typed: typed),
      ),
      settle: settle,
    );
    return frame;
  }

  Finder onCardOf(String name, String words) => find.descendant(
    of: find.ancestor(of: find.text(name), matching: find.byType(PlaceCard)),
    matching: find.text(words),
  );

  testWidgets('the sum in the one chosen, and the rate of every place', (
    tester,
  ) async {
    final book = FakeBook();
    await open(tester, book);
    expect(book.did, ['fetch']);
    expect(find.text('1 日圓 = 0.1980'), findsOneWidget);
    expect(find.text('5,051'), findsOneWidget);
    expect(onCardOf('日圓', '0.1980'), findsOneWidget);
    expect(onCardOf('美元', '32.32'), findsOneWidget);
    expect(onCardOf('韓圓', '0.02200'), findsOneWidget);
    expect(onCardOf('韓圓', '持平'), findsOneWidget);
    expect(find.text('漲跌比上週 · 12/25 各國央行公布的中間價'), findsOneWidget);
  });

  testWidgets('a card is chosen by a tap, the ends turned by theirs, and '
      'both kept', (tester) async {
    final book = FakeBook();
    await open(tester, book);
    await tester.tap(onCardOf('美元', '美元'));
    await tester.pump();
    expect(find.text('1 美元 = 32.32'), findsOneWidget);
    await tester.tap(find.byTooltip('對調'));
    await tester.pump();
    expect(book.asked, const Exchange(code: 'USD', back: true));
    expect(find.text('32,320'), findsOneWidget);
    expect(onCardOf('韓圓', '0.02200'), findsOneWidget);
  });

  testWidgets('the sum is typed on the calculator, in its own currency', (
    tester,
  ) async {
    final book = FakeBook();
    final frame = await open(tester, book, typed: 25000);
    await tester.tap(find.text('1,000'));
    await tester.pump();
    expect(find.text('250'), findsOneWidget);
    await tester.tap(find.byTooltip('對調'));
    await tester.pump();
    await tester.tap(find.text('250'));
    await tester.pump();
    expect(frame.asked, ['type TWD', 'type JPY']);
  });

  testWidgets('closed with nothing typed, the sum stays', (tester) async {
    for (final typed in [null, 0]) {
      final book = FakeBook();
      await open(tester, book, typed: typed);
      await tester.tap(find.text('1,000'));
      await tester.pump();
      expect(book.asked.sum, 1000, reason: '$typed');
    }
  });

  testWidgets('走勢 opens on the one chosen, and back goes back', (tester) async {
    final frame = await open(tester, FakeBook());
    await tester.tap(find.text('走勢'));
    await tester.tap(find.byTooltip('返回'));
    expect(frame.asked, hasLength(2));
    expect(frame.asked.first, contains('JPY'));
    expect(frame.asked.last, 'back');
  });

  testWidgets('a card tapped again, once chosen, opens its line', (
    tester,
  ) async {
    final book = FakeBook();
    final frame = await open(tester, book);
    await tester.tap(onCardOf('美元', '美元'));
    await tester.pump();
    expect(book.asked.code, 'USD');
    expect(frame.asked, isEmpty);
    await tester.tap(onCardOf('美元', '美元'));
    await tester.pump();
    expect(frame.asked.single, contains('USD'));
    expect(book.asked, const Exchange(code: 'USD'));
  });

  testWidgets('opened from an account in another currency, that one is '
      'turned into NT\$, and among the cards from then on', (tester) async {
    final book = FakeBook();
    await open(tester, book, id: 'VND');
    expect(book.asked, const Exchange(code: 'VND', back: true));
    expect(book.shown, ['JPY', 'USD', 'KRW', 'VND']);
    expect(find.text('1,000 越南盾 = 1.250'), findsOneWidget);
  });

  testWidgets('hiding the one chosen chooses the first left', (tester) async {
    final book = FakeBook();
    await open(tester, book);
    await tester.tap(find.text('新增'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日本'));
    await tester.pumpAndSettle();
    expect(book.shown, ['USD', 'KRW']);
    expect(book.asked.code, 'USD');
  });

  testWidgets('come back to, it looks again', (tester) async {
    final book = FakeBook();
    await open(tester, book);
    backToApp(tester);
    expect(book.did, ['fetch', 'fetch']);
    await onScreen(tester, const SizedBox());
    backToApp(tester);
    expect(book.did, hasLength(2), reason: 'closed, no more');
  });

  testWidgets('before any rates it says it is looking, then why there are '
      'none, and tries again', (tester) async {
    final book = FakeBook(days: RateDays(const []))..fetching = true;
    await open(tester, book, settle: false);
    expect(find.bySemanticsLabel('正在下載匯率'), findsOneWidget);
    book
      ..fetching = false
      ..problem = '沒有連上'
      ..changed();
    await tester.pump();
    expect(find.text('沒有連上'), findsOneWidget);
    await tester.tap(find.text('再試一次'));
    expect(book.did, ['fetch', 'fetch now']);
    book
      ..problem = null
      ..canFetch = false
      ..changed();
    await tester.pump();
    expect(find.text('還沒有匯率'), findsOneWidget);
    expect(find.text('再試一次'), findsNothing);
  });

  testWidgets('with rates of the last time it says so, under them', (
    tester,
  ) async {
    final book = FakeBook()..problem = '這是上次的匯率';
    await open(tester, book);
    expect(find.byType(PlaceCard), findsNWidgets(3));
    expect(find.text('這是上次的匯率'), findsOneWidget);
    await tester.tap(find.text('再試一次'));
    expect(book.did.last, 'fetch now');
  });
}
