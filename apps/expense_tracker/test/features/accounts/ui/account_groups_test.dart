import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/widgets/shown_amounts.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_card.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_groups.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_trend.dart';
import 'package:expense_tracker/src/features/accounts/ui/accounts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  setUpAll(loadFonts);

  Finder group(AccountKind kind) =>
      find.byWidgetPredicate((w) => w is AccountGroup && w.kind == kind);
  Finder within(AccountKind kind, Finder what) =>
      find.descendant(of: group(kind), matching: what);

  testWidgets('the accounts stand under their kinds, each with its sum, the '
      'cards with what is to pay', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 2400, book: ledger);
    await go(tester, ['帳戶']);
    expect(
      [
        for (final g in tester.widgetList<AccountGroup>(
          find.byType(AccountGroup),
        ))
          g.kind,
      ],
      [
        AccountKind.cash,
        AccountKind.wallet,
        AccountKind.bank,
        AccountKind.card,
      ],
    );
    for (final kind in walletKinds) {
      final accounts = [
        for (final a in ledger.accounts.open)
          if (a.kind == kind) a,
      ];
      expect(within(kind, find.text('${accounts.length}')), findsOneWidget);
      expect(
        within(kind, find.byType(AccountCard)),
        findsNWidgets(accounts.length),
      );
      if (kind == AccountKind.card) continue;
      final sum = accounts.fold(
        0,
        (sum, a) => sum + ledger.balanceService.balance(a.id),
      );
      expect(within(kind, find.text(ledger.money(sum))), findsOneWidget);
    }
    expect(within(AccountKind.card, find.text('應繳 7,680')), findsOneWidget);
    // Two to a row on a small phone.
    final cards = within(AccountKind.cash, find.byType(AccountCard));
    expect(
      tester.getTopLeft(cards.at(0)).dy,
      tester.getTopLeft(cards.at(1)).dy,
    );
    // A tap opens its page.
    await tester.tap(cards.at(0));
    await tester.pumpAndSettle();
    expect(find.byType(AccountTrend), findsOneWidget);
  });

  test('a group stands where its first account does', () {
    const a = Account('a', '甲', AccountKind.bank, 0);
    const b = Account('b', '乙', AccountKind.cash, 0);
    const c = Account('c', '丙', AccountKind.bank, 0);
    final groups = accountGroups(const [a, b, c]);
    expect([...groups.keys], [AccountKind.bank, AccountKind.cash]);
    expect(groups[AccountKind.bank], [a, c]);
  });
}
