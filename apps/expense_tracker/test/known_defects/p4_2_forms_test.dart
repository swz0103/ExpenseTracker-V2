// Work package 4.2: forms keep what the person typed.
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/app/composer_editors.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';

Ledger book(List<Entry> entries) => ledgerOf(
  today: day(2026, 10, 4),
  accounts: const [
    Account('bank', '銀行', AccountKind.bank, 100000),
    Account('cash', '現金', AccountKind.cash, 2000),
    Account('card', '信用卡', AccountKind.card, 0),
    Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
  ],
  categories: [
    Category('飲食', 'food', 0xFF5C9A83),
    Category('居家', 'home', 0xFF5B8DB0),
    Category('交通', 'car', 0xFF5C9A83),
  ],
  entries: entries,
);

void main() {
  test(
    'ENT-02: switching to a foreign account does not drop a split silently',
    () {
      final form = ComposeForm(book(const []), type: EntryType.expense)
        ..setAmount(300)
        ..category = '飲食'
        ..toggleSplit()
        ..setPart(0, 200)
        ..addPart('居家');
      form
        ..account = 'usd'
        ..home = 9500;
      final built = form.build();
      // Either the form still holds the split and the entry keeps it, or
      // the form let go of it and no longer shows one.
      expect(built.parts.isNotEmpty, form.parts != null);
    },
  );

  group('ENT-03: closing 記一筆 with something typed', () {
    Future<Ledger> open(WidgetTester tester) async {
      final ledger = demoLedger();
      tester.view.physicalSize = const Size(420, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    openComposer(context, ledger, editors: composerEditors),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('金額'));
      await tester.pumpAndSettle();
      for (final key in ['C', '1', '2', '0', Words.done]) {
        await tester.tap(find.byKey(Keys.calc(key)));
        await tester.pumpAndSettle();
      }
      return ledger;
    }

    /// What closing did: 記一筆 is still open, asking whether to throw
    /// the change away, and nothing is kept until the person answers.
    void asks(WidgetTester tester, Ledger ledger) {
      expect(find.byKey(Keys.save), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('要捨棄修改嗎？'), findsOneWidget);
      expect(find.byKey(Keys.confirm), findsOneWidget);
      expect(find.byKey(Keys.confirmCancel), findsOneWidget);
      expect(ledger.drafts.of('expense'), isNull);
      expect(ledger.entries.all, hasLength(demoLedger().entries.all.length));
    }

    testWidgets('the system back key asks first', (tester) async {
      final ledger = await open(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      asks(tester, ledger);
    });

    testWidgets('a tap on the scrim asks first', (tester) async {
      final ledger = await open(tester);
      await tester.tapAt(const Offset(210, 20));
      await tester.pumpAndSettle();
      asks(tester, ledger);
    });
  });

  test(
    'ENT-05: picking a merchant keeps the account and category already chosen',
    () {
      final ledger = book([
        entryOf(
          'a',
          day(2026, 9, 1),
          EntryType.expense,
          100,
          'cash',
          category: '居家',
          merchant: '全聯',
        ),
      ]);
      final form = ComposeForm(ledger, type: EntryType.expense)
        ..pickAccount('card')
        ..pickCategory('交通')
        ..pickMerchant('全聯');
      expect(form.account, 'card');
      expect(form.category, '交通');
      // Nothing picked yet: the merchant still brings both.
      final fresh = ComposeForm(ledger, type: EntryType.expense)
        ..pickMerchant('全聯');
      expect((fresh.account, fresh.category), ('cash', '居家'));
      // Picked through the account card, as the screen does.
      final viaCard = ComposeForm(ledger, type: EntryType.expense)
        ..receiveInto('card')
        ..pickMerchant('全聯');
      expect((viaCard.account, viaCard.category), ('card', '居家'));
    },
  );

  test(
    'ENT-06: editing a transfer previews balances without counting it twice',
    () {
      final moved = entryOf(
        't',
        day(2026, 10, 1),
        EntryType.transfer,
        1000,
        'bank',
        to: 'cash',
      );
      final ledger = book([moved]);
      // Bank 100000 - 1000 = 99000; cash 2000 + 1000 = 3000.
      expect(ledger.balanceService.balance('bank'), 99000);
      final form = ComposeForm(
        ledger,
        type: EntryType.transfer,
        editing: moved,
      );
      // Saving the same 1,000 again leaves the balances as they are.
      expect(form.fromAfter, 99000);
      expect(form.toAfter, 3000);
      // Changed to 1,500: the preview moves by the 500 more only.
      form.setAmount(1500);
      expect((form.fromAfter, form.toAfter), (98500, 3500));
      // A new transfer of 1,000 still counts against today's balances.
      final fresh = ComposeForm(ledger, type: EntryType.transfer)
        ..setFrom('bank')
        ..setTo('cash')
        ..setAmount(1000);
      expect((fresh.fromAfter, fresh.toAfter), (98000, 4000));
    },
  );

  test(
    'R109-3: editing a transfer dated ahead previews as entering it new',
    () {
      // Today is 10/4 in this book; the transfer is dated 10/20 (預定).
      final ahead = entryOf(
        't',
        day(2026, 10, 20),
        EntryType.transfer,
        1000,
        'bank',
        to: 'cash',
      );
      final ledger = book([ahead]);
      // Not in today's balances yet.
      expect(ledger.balanceService.balance('bank'), 100000);
      final form = ComposeForm(
        ledger,
        type: EntryType.transfer,
        editing: ahead,
      );
      final fresh = ComposeForm(ledger, type: EntryType.transfer)
        ..setFrom('bank')
        ..setTo('cash')
        ..setAmount(1000);
      expect((form.fromAfter, form.toAfter), (99000, 3000));
      expect((form.fromAfter, form.toAfter), (fresh.fromAfter, fresh.toAfter));
    },
  );
}
