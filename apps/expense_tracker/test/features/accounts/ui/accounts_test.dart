import 'package:design/components/marks.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/old_shapes_step.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/widgets/shown_amounts.dart';
import 'package:expense_tracker/src/features/accounts/ui/accounts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

/// 我的帳戶 with 找不到的帳戶 (review 112, R112-1): outside net worth, it
/// is listed only under 已封存, its records count in no figure, and its
/// form says it is not counted.
void main() {
  testWidgets('找不到的帳戶 is listed under 已封存 only, counts in no figure, '
      'and its form says it is not counted', (tester) async {
    final today = day(2026, 10, 4);
    final ledger = ledgerOf(
      today: today,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 500000),
        missingAccount,
      ],
      entries: [
        // Moved by book step 9: NT$7,000 out of it, NT$50,000 into it.
        entryOf(
          'gone-out',
          day(2026, 9, 26),
          EntryType.transfer,
          7000,
          missingAccountId,
          to: 'bank',
        ),
        entryOf(
          'gone-pay',
          day(2026, 9, 25),
          EntryType.income,
          50000,
          missingAccountId,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: AccountsPage(
            ledger: ledger,
            nav: Nav(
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

    // Net worth is the bank's alone: what the records did to the archived
    // account is counted nowhere, as before the step.
    expect(ledger.balanceService.netWorth(today).net, 507000);
    expect(find.text(ledger.money(507000)), findsWidgets);
    expect(find.text(ledger.money(550000)), findsNothing);
    // One account on the wallet; 找不到的帳戶 is a chip under 已封存.
    expect(walletAccounts(ledger).map((a) => a.id), ['bank']);
    expect(find.text('已封存'), findsOneWidget);
    final chip = find.widgetWithText(ActionChip, missingAccountName);
    expect(chip, findsOneWidget);

    // Its form: 計入資產與淨資產 off.
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    final counted = find.byWidgetPredicate(
      (w) => w is TickSwitch && w.label == '計入資產與淨資產',
    );
    expect(counted, findsOneWidget);
    expect(tester.widget<TickSwitch>(counted).value, isFalse);
  });
}
