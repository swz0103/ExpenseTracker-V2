/// Checks the amount typed on the keypad under the form: a sum that is
/// no amount (below zero, past the most an amount may be) is neither
/// kept nor put aside on any way out of the form, and what it came to
/// before is not kept in its place; on an account of other decimals the
/// number typed stays, and typing goes on from it.
library;

import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart'
    show AmountHero;
import 'package:expense_tracker/src/features/entries/model/compose_draft.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart'
    show ComposeMode;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/compose_sheet.dart';
import '../../../support/places.dart';

void main() {
  late Ledger ledger;
  late int before;
  setUp(() {
    ledger = demoLedger();
    before = ledger.entries.length;
  });

  const negative = '金額不能小於 0';
  Finder inHero(String words) =>
      find.descendant(of: find.byType(AmountHero), matching: find.text(words));

  for (final (sum, typed, why) in const [
    ('1 2 − 2 0', '12−20', negative),
    ('1 00 − 3 0 − 8 0', '100−30−80', negative),
    (
      '5 00 00 00 00 + 5 00 00 00 00',
      '500000000+500000000',
      '金額不能超過 999,999,999',
    ),
  ]) {
    testWidgets('$typed is not kept by ✓, which says why until it is an '
        'amount', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, sum);
      // No figure stands for it: not what the keys came to before.
      expect(inHero('0'), findsOneWidget);
      expect(inHero(typed), findsOneWidget);
      await pressSave(tester);
      expect(ledger.entries.length, before);
      expect(find.text(why), findsOneWidget);
      // Put right, it is kept: 7.
      await pressPad(tester, [for (final _ in typed.split('')) '⌫'].join(' '));
      await pressPad(tester, '7');
      expect(find.text(why), findsNothing);
      await pressSave(tester);
      expect(ledger.entries.all.skip(before).single.amount, 7);
    });
  }

  testWidgets('an entry being changed keeps its amount when the sum typed '
      'on it is no amount', (tester) async {
    final entry = ledger.entries.all.lastWhere(
      (e) => e.type == EntryType.expense && e.amount == 240,
    );
    await openSheet(tester, ledger, entry: entry);
    await go(tester, [Words.edit]);
    // Its note stands in the keypad's place until folded away.
    await tester.tap(find.byKey(Keys.extras));
    await tester.pumpAndSettle();
    // 240−900.
    await pressPad(tester, '− 9 00');
    await pressSave(tester);
    expect(find.text(negative), findsOneWidget);
    expect(ledger.entries.byId(entry.id)!.amount, 240);
  });

  testWidgets('the ✓ beside 商家、標籤、備註 does not keep it either', (tester) async {
    await openSheet(tester, ledger);
    await pressPad(tester, '1 2 − 2 0');
    await tester.tap(find.byKey(Keys.extras));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.pad('7')), findsNothing);
    await pressSave(tester);
    expect(ledger.entries.length, before);
    expect(find.text(negative), findsOneWidget);
  });

  testWidgets('a trade\'s shares that came to no number are none, also '
      'once the keys have moved to the price', (tester) async {
    await openSheet(tester, ledger, type: EntryType.buy);
    await pressPad(tester, '1 0 0 − 2 0 0');
    await pressSave(tester);
    expect(find.text(negative), findsOneWidget);
    await go(tester, ['成交價']);
    await pressPad(tester, '5 0');
    await pressSave(tester);
    expect(ledger.entries.length, before);
    // The price the same: 50−60, then back on the shares.
    await pressPad(tester, '− 6 0');
    await go(tester, ['股數']);
    await pressPad(tester, '1 0');
    await pressSave(tester);
    expect(ledger.entries.length, before);
  });

  testWidgets('a dividend whose cash came to no amount is not kept as '
      'one without cash', (tester) async {
    // Shares are given beside it, so none in cash would be a dividend too.
    final given = Entry(
      id: '',
      date: ledger.today,
      type: EntryType.dividend,
      amount: 0,
      account: 'bank',
      category: dividendCategory,
      holding: '2330',
      shares: 10,
    );
    await openSheet(tester, ledger, draft: given);
    await pressPad(tester, '1 2 − 2 0');
    await pressSave(tester);
    expect(ledger.entries.length, before);
    expect(find.text(negative), findsOneWidget);
  });

  testWidgets('put aside, the form keeps no amount for it', (tester) async {
    await openSheet(tester, ledger);
    await pressPad(tester, '1 2 − 2 0');
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    final drafts = ComposeDrafts(
      ledger.drafts,
      ledger.attachmentCommands,
      ledger.categories,
    );
    expect(drafts[ComposeMode.expense]!.entry.amount, 0);
  });

  testWidgets('another tab does not take the sum over, and it is there, '
      'still refused, on the way back', (tester) async {
    await openSheet(tester, ledger);
    await pressPad(tester, '1 2 − 2 0');
    await go(tester, ['^收入']);
    expect(inHero('12−20'), findsNothing);
    await go(tester, ['^支出']);
    expect(inHero('12−20'), findsOneWidget);
    await pressSave(tester);
    expect(ledger.entries.length, before);
    expect(find.text(negative), findsOneWidget);
    // 重填 does away with it.
    await tester.tap(find.byTooltip('全部清掉'));
    await tester.pumpAndSettle();
    expect(inHero('12−20'), findsNothing);
  });

  testWidgets('the amount set on the calculator takes its place', (
    tester,
  ) async {
    await openSheet(tester, ledger);
    await pressPad(tester, '1 2 − 2 0');
    await go(tester, ['金額']);
    for (final key in ['C', '8', Words.done]) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
    expect(find.text(negative), findsNothing);
    await pressSave(tester);
    expect(ledger.entries.all.skip(before).single.amount, 8);
  });

  testWidgets('on a US\$ account 50 stays 50, in dollars, and the keys go on '
      'from it', (tester) async {
    ledger.accountCommands.addAccount(
      const Account('usd', '美元帳戶', AccountKind.bank, 0, currency: 'USD'),
    );
    await openSheet(tester, ledger);
    await pressPad(tester, '5 0');
    await go(tester, ['付款帳戶：美元帳戶']);
    expect(inHero('−50.00'), findsOneWidget);
    await pressPad(tester, '. 2 5');
    expect(inHero('−50.25'), findsOneWidget);
    // Cleared there, the keys go on in cents; back in NT\$, in whole ones.
    await pressPad(tester, '⌫ ⌫ ⌫ ⌫ ⌫ 7');
    expect(inHero('−7.00'), findsOneWidget);
    await pressPad(tester, '⌫');
    await go(tester, ['付款帳戶：隨身現金']);
    await pressPad(tester, '8');
    expect(inHero('−8'), findsOneWidget);
    await pressSave(tester);
    final made = ledger.entries.all.skip(before).single;
    expect((made.account, made.amount), ('cash', 8));
  });
}
