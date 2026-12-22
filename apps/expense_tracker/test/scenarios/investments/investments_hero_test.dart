/// The investments hero's 未實現 and 已實現, and the sold-out card, for a
/// stock a capital reduction left with cost and no shares (review 42 #3).
library;

import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/investments_pages.dart';

Entry _trade(String id, int day, EntryType type, int amount, int shares) =>
    Entry(
      id: id,
      date: DateTime.utc(2026, 10, day),
      type: type,
      amount: amount,
      account: 'bank',
      category: type == EntryType.dividend
          ? dividendCategory
          : investmentCategory,
      holding: '2330',
      shares: shares,
    );

void main() {
  testWidgets('a stock with no shares left shows no unrealised loss; what '
      'the reduction did not return is realised', (tester) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 9),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 1000000)],
      categories: [],
      entries: [
        _trade('b', 1, EntryType.buy, 100000, 1000),
        _trade('s', 3, EntryType.sell, 70000, 500),
        _trade('r', 5, EntryType.dividend, 10000, -500),
      ],
      holdings: const [
        Holding('2330', '台積電', shares: 0, price: 100, cost: 0, change: 0),
      ],
      budgets: const [],
      recurring: const [],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: investmentsPage(
            ledger,
            Nav(
              open: (_) {},
              back: () {},
              compose: ({type = EntryType.expense, entry, draft}) async {},
              showEntry: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // No shares: 市值 0 against no cost, so nothing unrealised.
    expect(find.text('−40,000'), findsNothing);
    expect(find.text('−100.0%'), findsNothing);
    // 70,000 + 10,000 − 100,000 = −20,000, all realised: 已實現, and what
    // the stock made in all on its card, as its page says.
    expect(find.text('−20,000'), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('2330')),
        matching: find.text('−20,000'),
      ),
      findsOneWidget,
    );
  });
}
