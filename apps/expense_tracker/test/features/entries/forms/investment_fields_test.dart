/// Checks the investment fields of the composer: a buy, a sale and a
/// dividend are recorded with the shares, price, fee, tax and premium
/// shown and changed on them; a sale of more than is held and a capital
/// reduction past the holding are refused; shares given or taken away
/// change the holding.
library;

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/app/composer_editors.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  late Ledger ledger;
  setUp(() => ledger = demoLedger());

  /// Opens the composer as 記一筆 does, on the tab of [type].
  Future<void> open(
    WidgetTester tester, {
    EntryType type = EntryType.expense,
    Entry? draft,
  }) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openComposer(
                context,
                ledger,
                editors: composerEditors,
                type: type,
                draft: draft,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String digits) async {
    for (final key in ['C', ...digits.split(''), Words.done]) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
  }

  List<Entry> added(int before) => ledger.entries.all.skip(before).toList();

  /// [digits] on the keypad under the form, into the figure boxed.
  Future<void> keys(WidgetTester tester, String digits) async {
    for (final key in digits.split('')) {
      await tester.tap(find.byKey(Keys.pad(key)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  /// 投資 with [code] picked, [shares] at [price], typed on the keypad
  /// (the shares boxed first, then the price once its card is tapped).
  Future<void> trade(
    WidgetTester tester,
    String code,
    String shares,
    String price,
  ) async {
    await go(tester, [code]);
    await keys(tester, shares);
    await go(tester, ['成交價']);
    await keys(tester, price);
  }

  testWidgets('a buy is recorded with its shares, price and the fee changed', (
    tester,
  ) async {
    final count = ledger.entries.length;
    final held = ledger.holding('2330')!.shares;
    await open(tester, type: EntryType.buy);
    await trade(tester, '2330 台積電', '1000', '1000');
    // What it comes to: the trade and the broker's fee worked out.
    expect(find.text('1,000,855'), findsOneWidget);
    await go(tester, ['手續費 855', '手續費（試算）']);
    await type(tester, '500');
    expect(find.bySemanticsLabel('手續費：500'), findsOneWidget);
    expect(find.text('1,000,500'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect(
      (made.type, made.holding, made.shares, made.amount, made.fee),
      (EntryType.buy, '2330', 1000, 1000000, 500),
    );
    expect(ledger.holding('2330')!.shares, held + 1000);
  });

  /// A buy of 1,000 shares for 1,000,000 begun on [date], its fee not
  /// yet set (0).
  Entry buyOn(DateTime date) => Entry(
    id: '',
    date: date,
    type: EntryType.buy,
    amount: 1000000,
    account: 'broker',
    holding: '2330',
    shares: 1000,
  );

  testWidgets('a trade before a holiday settles after it', (tester) async {
    // Wed 2026-10-07: Thu 10-08 is day 1, Fri 10-09 is 補假, then the
    // weekend, so Mon 10-12 is day 2.
    await open(tester, draft: buyOn(DateTime.utc(2026, 10, 7)));
    await go(tester, ['手續費 0']);
    expect(find.text('10/12'), findsOneWidget);
    expect(find.textContaining('未含國定假日'), findsNothing);
  });

  testWidgets('a trade in a year with no holidays on record says so', (
    tester,
  ) async {
    // Wed 2028-01-05 + 2 weekdays = Fri 01-07; 2028 is in no table.
    await open(tester, draft: buyOn(DateTime.utc(2028, 1, 5)));
    await go(tester, ['手續費 0']);
    expect(find.text('1/7（未含國定假日）'), findsOneWidget);
  });

  testWidgets('a sale shows what it made and is recorded with its tax', (
    tester,
  ) async {
    final count = ledger.entries.length;
    final held = ledger.holding('2330')!.shares;
    await open(tester, type: EntryType.sell);
    await go(tester, ['賣出']);
    await trade(tester, '2330 台積電', '100', '1500');
    await go(tester, ['手續費', '平均成本']);
    expect(find.text('已實現損益'), findsOneWidget);
    await go(tester, ['證交稅（試算）']);
    await type(tester, '400');
    await save(tester);
    final made = added(count).single;
    expect(
      (made.type, made.shares, made.amount, made.tax),
      (EntryType.sell, 100, 150000, 400),
    );
    expect(ledger.holding('2330')!.shares, held - 100);
  });

  testWidgets('a sale of shares bought that day can be 當沖, which halves '
      'its tax', (tester) async {
    final today = ledger.today;
    ledger.entryCommands.add(
      Entry(
        id: 'morning',
        date: today,
        type: EntryType.buy,
        amount: 1000000,
        account: ledger.accounts.all.first.id,
        category: investmentCategory,
        holding: '2330',
        shares: 1000,
      ),
    );
    final count = ledger.entries.length;
    await open(tester);
    await go(tester, ['投資', '賣出']);
    await trade(tester, '2330 台積電', '1000', '1000');
    // 1,000,000 x 0.3% and, as a day trade, x 0.15%.
    await go(tester, ['證交稅 3,000']);
    await go(tester, ['當沖']);
    expect(find.bySemanticsLabel('證交稅（試算）：1,500'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect((made.dayTrade, made.tax), (true, 1500));
  });

  testWidgets('a sale of shares from before offers no 當沖', (tester) async {
    await open(tester);
    await go(tester, ['投資', '賣出']);
    await trade(tester, '2330 台積電', '10', '1000');
    await go(tester, ['證交稅 30']);
    expect(find.text('成本算法'), findsOneWidget);
    expect(find.text('當沖'), findsNothing);
  });

  testWidgets('selling more than is held is refused', (tester) async {
    final count = ledger.entries.length;
    final held = ledger.holding('2330')!.shares;
    await open(tester);
    await go(tester, ['投資', '賣出']);
    await trade(tester, '2330 台積電', '${held + 1}', '1000');
    await save(tester);
    expect(find.text('賣出股數超過持股'), findsOneWidget);
    expect(ledger.entries.length, count);
  });

  testWidgets('a dividend is recorded with its premium', (tester) async {
    final count = ledger.entries.length;
    await open(tester, type: EntryType.dividend);
    await go(tester, ['股息', '2330 台積電', '股息金額']);
    await type(tester, '30000');
    // Over 20,000, the premium is worked out: 2.11%.
    await go(tester, ['二代健保 633']);
    await go(tester, ['二代健保：633']);
    await type(tester, '600');
    await save(tester);
    final made = added(count).single;
    expect(
      (made.type, made.holding, made.amount, made.tax, made.shares),
      (EntryType.dividend, '2330', 30000, 600, 0),
    );
  });

  testWidgets("an ETF's is kept with no premium until the one on its notice "
      'is typed', (tester) async {
    final count = ledger.entries.length;
    await open(tester, type: EntryType.dividend);
    await go(tester, ['股息', '0056 元大高股息', '股息金額']);
    await type(tester, '30000');
    await go(tester, ['配股、二代健保、備註']);
    expect(find.text('二代健保不自動算，照收益分配通知書填'), findsOneWidget);
    expect(find.textContaining('會自動算'), findsNothing);
    await go(tester, ['二代健保：0']);
    await type(tester, '120');
    await save(tester);
    final made = added(count).single;
    expect((made.holding, made.amount, made.tax), ('0056', 30000, 120));
  });

  testWidgets('shares given as a dividend are added to the holding', (
    tester,
  ) async {
    final held = ledger.holding('0056')!.shares;
    await open(tester, type: EntryType.dividend);
    await go(tester, ['股息', '0056 元大高股息', '股息金額']);
    await type(tester, '100');
    await go(tester, ['配股、二代健保、備註', '配股', '配股增加']);
    await type(tester, '50');
    await save(tester);
    expect(ledger.holding('0056')!.shares, held + 50);
  });

  testWidgets('shares given beside the cash count at par towards the '
      'premium', (tester) async {
    final count = ledger.entries.length;
    await open(tester, type: EntryType.dividend);
    await go(tester, ['股息', '2330 台積電', '股息金額']);
    await type(tester, '15000');
    await go(tester, ['配股、二代健保、備註', '配股', '配股增加']);
    // 15,000 cash and 1,000 shares at NT\$10: 25,000, so 2.11% is 528,
    // withheld from the cash.
    await type(tester, '1000');
    expect(find.textContaining('二代健保 528'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect((made.amount, made.shares, made.tax), (15000, 1000, 528));
  });

  // One far above what they cost, one far below.
  for (final (made, amount) in [('a gain', 9000000), ('a loss', 100)]) {
    testWidgets('with amounts hidden, $made on a sale is dots in the colour '
        'of neither', (tester) async {
      ledger.amounts.toggle();
      await open(
        tester,
        draft: Entry(
          id: '',
          date: ledger.today,
          type: EntryType.sell,
          amount: amount,
          account: 'bank',
          category: '',
          holding: ledger.holdings.all.first.code,
          shares: 100,
        ),
      );
      await go(tester, [Words.fee]);
      expect(find.textContaining('成本 ••••'), findsOneWidget);
      final told = tester.widget<Text>(find.text('••••'));
      expect(told.style!.color, AppColors.ink);
      expect(told.semanticsLabel, '金額已隱藏');
    });
  }

  testWidgets('a capital reduction takes shares away, no more than held', (
    tester,
  ) async {
    final count = ledger.entries.length;
    final held = ledger.holding('0056')!.shares;
    await open(tester, type: EntryType.dividend);
    await go(tester, ['股息', '0056 元大高股息', '配股、二代健保、備註', '減資', '減資減少']);
    await type(tester, '${held + 1}');
    await save(tester);
    expect(find.textContaining('減少的股數超過持股'), findsOneWidget);
    await go(tester, ['減資減少']);
    await type(tester, '10');
    await save(tester);
    expect(added(count).single.shares, -10);
    expect(ledger.holding('0056')!.shares, held - 10);
  });

  testWidgets('a stock from the whole list is the one traded', (tester) async {
    final count = ledger.entries.length;
    await open(tester, type: EntryType.buy);
    await go(tester, ['全部標的', '2603']);
    // The boxed 股數 tapped again opens the calculator; 成交價 tapped
    // once boxes it, a second time opens the calculator for it.
    await go(tester, ['股數']);
    await type(tester, '1');
    await go(tester, ['成交價', '成交價']);
    await type(tester, '200');
    await save(tester);
    expect(added(count).single.holding, '2603');
  });

  for (final (code, said) in [
    ('AAPL', '找不到「AAPL」的股價，市值以成本估算'),
    ('00668k', '「00668K」以外幣交易，不抓股價，市值以成本估算'),
  ]) {
    testWidgets('a new stock, $code, whose price is not fetched says why', (
      tester,
    ) async {
      await open(tester, type: EntryType.buy);
      await go(tester, ['全部標的', Words.add]);
      await tester.enterText(find.byType(TextField).last, code);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text(said), findsOneWidget);
    });
  }

  testWidgets('a sale says how many are held and the last close; a price far '
      'from it is asked about', (tester) async {
    await open(tester, type: EntryType.sell);
    await go(tester, ['0050 台灣50']);
    expect(find.text('持有 3,000'), findsOneWidget);
    expect(find.text('收盤 58.2'), findsOneWidget);
    await keys(tester, '1000');
    await go(tester, ['成交價']);
    await keys(tester, '58');
    expect(find.textContaining('差很多'), findsNothing);
    await keys(tester, '0');
    expect(find.text('成交價和收盤 58.2 差很多，再看一下'), findsOneWidget);

    // Bought, there is nothing to sell from.
    await go(tester, ['買進']);
    expect(find.text('持有 3,000'), findsNothing);
    expect(find.text('收盤 58.2'), findsOneWidget);
  });

  testWidgets('with 隱藏金額 on, the shares held are not told', (tester) async {
    ledger.amounts.toggle();
    await open(tester, type: EntryType.sell);
    await go(tester, ['0050 台灣50']);
    expect(find.textContaining('3,000'), findsNothing);
  });

  testWidgets('a split is worked out from 1 股變幾股, with no premium asked', (
    tester,
  ) async {
    final count = ledger.entries.length;
    await open(tester, type: EntryType.dividend);
    await go(tester, ['0050 台灣50', '配股、二代健保、備註']);
    expect(find.text('二代健保'), findsOneWidget);
    await go(tester, ['分割']);
    expect(find.text('二代健保'), findsNothing);
    expect(find.text('照持有的 3,000 股算，不足一股不算'), findsOneWidget);
    await go(tester, ['計算']);
    await type(tester, '4');
    expect(find.text('9,000 股'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect((made.split, made.shares, made.amount), (true, 9000, 0));
    expect(ledger.holding('0050')!.shares, 12000);
  });
}
