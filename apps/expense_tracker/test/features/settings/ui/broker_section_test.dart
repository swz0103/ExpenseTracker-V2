import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/settings/ui/broker_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  testWidgets('what the broker charges: two examples worked out, the '
      'discounts and the least fees, each kept by a tap', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ledger = Ledger(
      today: DateTime(2026, 12, 1),
      accounts: const [],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    addTearDown(ledger.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: BrokerSection(
              book: ledger.settings,
              setBroker: ledger.settingsCommands.setBroker,
              bookChanges: ledger.watch(const {}),
            ),
          ),
        ),
      ),
    );
    // 0.1425% of 100,000 at 6 折, and the least of an odd lot.
    expect(find.text('整股 100,000 元'), findsOneWidget);
    expect(find.text('85 元'), findsOneWidget);
    expect(find.text('零股 1,000 元'), findsOneWidget);
    // Every choice offered, in its rows (review 16).
    for (final choice in ['不打折', '6 折', '5 折', '3.8 折', '2.8 折', '2 折']) {
      expect(find.text(choice), findsOneWidget, reason: choice);
    }
    await go(tester, ['^2.8 折']);
    // Kept in the book (D146), so a backup carries it.
    expect(ledger.settings.broker.discount, 2800);
    expect(find.text('39 元'), findsOneWidget);
    // D136: the least of each lot is its own.
    await go(tester, ['^10 元']);
    expect(ledger.settings.broker.minimums.boardLot, 10);
    expect(ledger.settings.broker.minimums.oddLot, 1);
    await go(tester, ['^0 元']);
    expect(ledger.settings.broker.minimums.boardLot, 10);
    expect(ledger.settings.broker.minimums.oddLot, 0);
  });
}
