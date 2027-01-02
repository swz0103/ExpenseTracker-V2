import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_dividend_card.dart';
import 'package:ledger_investments/src/feature/holding_trades.dart';

import '../support/fake_investments.dart';

void main() {
  /// The trades of [entries] on a wide page, with the text at [text].
  Future<void> open(
    WidgetTester tester,
    List<Entry> entries, {
    double text = 1,
  }) => onScreen(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(text)),
        child: ListView(
          children: holdingTrades(
            book: pageBook(FakeInvestments(entries: entries)),
            trades: entries,
            lots: const [],
            onOpen: (_) {},
          ),
        ),
      ),
    ),
    width: 600,
  );

  final day = DateTime.utc(2025, 10, 1);
  Entry buy(int amount, int shares) =>
      trade('b', EntryType.buy, day, amount, shares: shares);

  testWidgets('no trade, no heading', (tester) async {
    await open(tester, const []);
    expect(find.text('交易紀錄'), findsNothing);
  });

  testWidgets('the amount is beside the words, and under them when a large '
      "book's figures or large text leave no room", (tester) async {
    for (final (amount, shares, text, beside) in [
      (50000, 100, 1.0, true),
      (9876543210, 7, 1.0, false),
      (50000, 100, 2.0, false),
    ]) {
      await open(tester, [buy(amount, shares)], text: text);
      final words = tester.getRect(find.textContaining('成交價 '));
      final figure = tester.getRect(find.textContaining('−'));
      expect(figure.left >= words.right, beside, reason: '$amount at $text');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('each says the price it was written with', (tester) async {
    await open(tester, [
      Entry(
        id: 'p',
        date: day,
        type: EntryType.buy,
        amount: 289,
        account: 'bank',
        holding: '2330',
        shares: 3,
        price: 96.35,
      ),
      buy(289, 3),
    ]);
    expect(find.text('2025/10/1 · 成交價 96.35'), findsOneWidget);
    expect(find.text('2025/10/1 · 成交價 96.33'), findsOneWidget);
  });

  testWidgets('each on the tint of its kind, a dividend in gold', (
    tester,
  ) async {
    await open(tester, [
      buy(50000, 100),
      trade('s', EntryType.sell, day, 30000, shares: 50),
      trade('d', EntryType.dividend, day, 900),
    ]);
    final rows = {
      for (final r in tester.widgetList<HoldingTradeRow>(
        find.byType(HoldingTradeRow),
      ))
        r.title: (r.color, r.amount, r.amountColor),
    };
    expect(rows, {
      '買進 · 100 股': (buyColor, '−50,000', AppColors.ink),
      '賣出 · 50 股': (sellColor, '+30,000', AppColors.positive),
      '股息': (dividendColor, '+900', deepOf(dividendColor)),
    });
  });
}
