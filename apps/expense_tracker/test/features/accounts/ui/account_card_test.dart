import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_card.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_groups.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

Future<void> _show(
  WidgetTester tester,
  Ledger ledger,
  String id, {
  double scale = 1,
  double width = 154,
}) => tester.pumpWidget(
  MaterialApp(
    theme: appTheme(),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: AccountCard(ledger: ledger, account: ledger.account(id)),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final ledger = ledgerOf(
    today: day(2026, 10, 4),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 5000),
      Account('over', '透支', AccountKind.bank, -300),
      Account('card', '卡', AccountKind.card, 0, closingDay: 25, dueDay: 15),
      Account('usd', '美元', AccountKind.bank, 12345, currency: 'USD'),
    ],
    entries: [
      // Billed by the statement closing 9/25, due 10/15.
      entryOf('billed', day(2026, 9, 20), EntryType.expense, 7680, 'card'),
      // After it closed: owed, not asked for yet.
      entryOf('since', day(2026, 9, 28), EntryType.expense, 3149, 'card'),
    ],
  );

  testWidgets('a credit card shows what its last statement asks, not all it '
      'owes, and the day it is due', (tester) async {
    // The test font is wider than the app's: room for both on one line.
    await _show(tester, ledger, 'card', width: 230);
    expect(find.text('7,680'), findsOneWidget);
    expect(find.text('10/15 繳'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('7,680')).label,
      contains('本期應繳 7,680 元'),
    );
    // At the right of the figure, on its line.
    final figure = tester.getRect(find.text('7,680'));
    final day = tester.getRect(find.text('10/15 繳'));
    expect(day.left, greaterThan(figure.right));
    expect(day.bottom, moreOrLessEquals(figure.bottom, epsilon: 1.5));
    // Under it where the two do not fit.
    await _show(tester, ledger, 'card', scale: 2);
    expect(
      tester.getRect(find.text('10/15 繳')).top,
      greaterThanOrEqualTo(tester.getRect(find.text('7,680')).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('once it is paid, what the next statement asks so far and the '
      'day that closes', (tester) async {
    final paid = ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 50000),
        Account('card', '卡', AccountKind.card, 0, closingDay: 25, dueDay: 15),
        Account('usd', '美卡', AccountKind.card, 0, currency: 'USD'),
      ],
      entries: [
        entryOf('billed', day(2026, 9, 20), EntryType.expense, 7680, 'card'),
        entryOf('since', day(2026, 9, 28), EntryType.expense, 3149, 'card'),
        entryOf(
          'paid',
          day(2026, 10, 2),
          EntryType.transfer,
          7680,
          'bank',
          to: 'card',
        ),
        entryOf('abroad', day(2026, 10, 3), EntryType.expense, 1000, 'usd'),
      ],
      rates: const {'USD': 30},
    );
    await _show(tester, paid, 'card', width: 230);
    expect(find.text('3,149'), findsOneWidget);
    expect(find.text('10/25 結帳'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('3,149')).label,
      contains('未出帳 3,149 元'),
    );
    // Their group: nothing to pay, so what is not billed yet; US$10 at
    // today's rate.
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: AccountGroup(
            ledger: paid,
            kind: AccountKind.card,
            accounts: [paid.account('card'), paid.account('usd')],
            onOpen: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('未出帳 3,449'), findsOneWidget);
  });

  testWidgets('an account shows its balance, red below nothing', (
    tester,
  ) async {
    await _show(tester, ledger, 'bank');
    expect(tester.widget<Text>(find.text('5,000')).style!.color, AppColors.ink);
    await _show(tester, ledger, 'over');
    expect(
      tester.widget<Text>(find.textContaining('300')).style!.color,
      AppColors.negative,
    );
  });

  testWidgets('a foreign one without a rate says no worth', (tester) async {
    await _show(tester, ledger, 'usd');
    expect(find.textContaining('123.45'), findsOneWidget);
    expect(find.textContaining('約'), findsNothing);
  });

  test('the kinds as the cards write them', () {
    expect(cardKindLabel(ledger.account('usd')), '銀行 · USD');
    expect(cardKindLabel(ledger.account('card')), '信用卡');
  });
}
