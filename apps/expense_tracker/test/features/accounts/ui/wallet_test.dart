import 'package:design/keys.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_card.dart';
import 'package:expense_tracker/src/features/accounts/ui/wallet.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('held and moved up, the cards turn through the front, and '
      'the one in front when let go stays', (tester) async {
    await show(tester, 360, 1, height: 1400);
    await go(tester, ['帳戶']);
    final before = tester.getTopLeft(find.text('日常信用卡')).dy;
    final start = tester.getCenter(find.text('日常信用卡'));
    final hold = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 0; i < 6; i++) {
      await hold.moveBy(const Offset(0, -15));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await hold.up();
    await tester.pumpAndSettle();
    // The card that was in front has moved up into the drum.
    expect(tester.getTopLeft(find.text('日常信用卡')).dy, lessThan(before));
    // Turned one card on, to the one before it: 完成 lays the stack down
    // with that one whole in front, and no other.
    await tester.tap(find.byKey(Keys.walletDone));
    await tester.pumpAndSettle();
    final wallet = tester.widget<Wallet>(find.byType(Wallet));
    expect(wallet.accounts[wallet.index].name, '家用現金');
    expect(
      [
        for (final card in tester.widgetList<AccountCard>(
          find.byType(AccountCard),
        ))
          if (card.front) card.account.name,
      ],
      ['家用現金'],
    );
  });
}
