import 'package:design/design_system.dart' show EmptyState;
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/past_splits.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart';

void main() {
  const etf = Holding(
    '0050',
    '元大台灣50',
    shares: 2700,
    price: 60,
    cost: 100000,
    change: 0,
  );

  // 300 shares before the split of one for four, 1,000 since, 500 sold:
  // 1,200 + 1,000 − 500 = 1,700.
  List<Entry> traded() {
    final buys = [
      past('a', shares: 300, amount: 45000, day: DateTime.utc(2024, 3, 4)),
      past('b', amount: 49200, day: DateTime.utc(2025, 7, 8)),
      past(
        's',
        type: EntryType.sell,
        shares: 500,
        amount: 28100,
        day: DateTime.utc(2025, 12, 1),
      ),
    ];
    return [
      ...buys,
      ...splitsKept('0050', buys, today: DateTime.utc(2026, 10, 9)),
    ];
  }

  testWidgets('a trade has the price it was written with', (tester) async {
    await openPast(
      tester,
      FakeInvestments(
        holdings: const [etf],
        entries: [
          past(
            'a',
            shares: 3,
            amount: 289,
            price: 96.35,
            day: DateTime.utc(2025, 3, 10),
          ),
          // An average of several fills; the other is worked back.
          past(
            'b',
            shares: 7,
            amount: 7674,
            price: 1096.3571,
            day: DateTime.utc(2025, 3, 11),
          ),
          past('c', shares: 3, amount: 289, day: DateTime.utc(2025, 3, 12)),
        ],
      ),
    );
    await tapOn(tester, '3 筆 · 剩 13 股');
    for (final words in ['3 股 · 96.35', '7 股 · 1,096.3571', '3 股 · 96.33']) {
      expect(find.text(words), findsOneWidget);
    }
  });

  testWidgets('a stock is worth its past shares still held, and folds its '
      'trades out', (tester) async {
    await openPast(
      tester,
      FakeInvestments(holdings: const [etf], entries: traded()),
    );
    // 1,700 × 60, in the card and over all.
    expect(find.text('102,000'), findsNWidgets(2));
    expect(find.text('不動帳戶餘額，也不算收支'), findsOneWidget);
    expect(find.text('3 筆 · 剩 1,700 股'), findsOneWidget);
    expect(find.text('2025/6/18 分割，多 900 股'), findsOneWidget);
    expect(find.text('賣出 500 股 · 56.2'), findsNothing);

    await tapOn(tester, '3 筆 · 剩 1,700 股');
    expect(find.text('賣出 500 股 · 56.2'), findsOneWidget);
    expect(find.text('1,000 股 · 49.2'), findsOneWidget);
    expect(find.text('2024/3/4'), findsOneWidget);
    await tapOn(tester, '3 筆 · 剩 1,700 股');
    expect(find.text('2024/3/4'), findsNothing);
  });

  testWidgets('the stock worth most is first; one trade says its own, 配股 '
      'its shares', (tester) async {
    await openPast(
      tester,
      FakeInvestments(
        holdings: const [
          Holding('1101', '1101', shares: 100, price: 30, cost: 0, change: 0),
          etf,
        ],
        entries: [
          past(
            'g',
            type: EntryType.dividend,
            code: '1101',
            shares: 100,
            amount: 0,
            day: DateTime.utc(2024, 9, 2),
          ),
          past('u', amount: 41300),
        ],
      ),
    );
    final words = [
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        t.data ?? t.textSpan!.toPlainText(),
    ];
    expect(words.indexOf('元大台灣50 0050'), lessThan(words.indexOf('1101')));
    expect(find.text('1,000 股 · 不記得日期'), findsOneWidget);
    // A stock with no name of its own says its code once.
    expect(find.text('配股 100 股 · 2024/9/2'), findsOneWidget);
    expect(find.text('3,000'), findsOneWidget);
  });

  testWidgets('with amounts hidden, no figure of the stocks is shown', (
    tester,
  ) async {
    await openPast(
      tester,
      FakeInvestments(holdings: const [etf], entries: traded(), hidden: true),
    );
    await tapOn(tester, '元大台灣50 0050');
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final words = t.data ?? t.textSpan!.toPlainText();
      expect(words, isNot(matches(RegExp(r'[\d,]+ 股|\d{2},\d{3}|49\.2'))));
    }
  });

  testWidgets('nothing written yet: what it is for, and the first trade', (
    tester,
  ) async {
    final frame = await openPast(tester, FakeInvestments());
    expect(find.byType(EmptyState), findsOneWidget);
    await tapOn(tester, '加一筆');
    expect(find.text('加一筆過往投資'), findsOneWidget);
    await tapOn(tester, '取消');
    expect(find.text('加一筆過往投資'), findsNothing);
    await tester.tap(find.byTooltip('返回'));
    expect(frame.asked, ['back']);
  });

  testWidgets('no statement is offered where none can be chosen', (
    tester,
  ) async {
    final book = FakeInvestments()..past.choosesFiles = false;
    await openPast(tester, book);
    expect(find.text('匯入對帳單（PDF、CSV）'), findsNothing);
  });
}
