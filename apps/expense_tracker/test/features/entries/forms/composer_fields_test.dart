/// Checks a loan repayment on the composer: the period it pays, proposed
/// by the draft and changed here, and the question a prepayment
/// asks, whose answer changes the loan's terms with the save; and the row
/// of accounts a spending is paid from.
library;

import 'dart:ui' show Tristate;

import 'package:design/display/amount.dart' show CountUnit;
import 'package:design/keys.dart';
import 'package:ledger_loans/ledger_loans.dart' show LoanProgress;
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/app/composer_editors.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/forms/composer_state.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart'
    show Picks;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/compose_sheet.dart';
import '../../../support/places.dart';

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  final today = DateTime.utc(2026, 10, 4);
  // 120,000 at no interest over 12 months, 7 paid by the person's count.
  Ledger book() => Ledger(
    today: today,
    loans: {
      'car': LoanTerms(
        rate: 0,
        months: 12,
        repay: LoanRepay.even,
        start: DateTime.utc(2026, 3, 4),
        anchor: (periods: 7, asOf: today),
      ),
    },
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 500000),
      Account('car', '車貸', AccountKind.loan, -50000, principal: 120000),
    ],
    categories: starterCategories(),
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  Future<void> open(WidgetTester tester, Ledger ledger, Entry draft) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openComposer(
                context,
                ledger,
                editors: composerEditors,
                type: EntryType.transfer,
                draft: draft,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String digits) async {
    for (final key in ['C', ...digits.split(''), Words.done]) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
  }

  testWidgets('the draft\'s period is shown, changed and kept', (tester) async {
    final ledger = book();
    final progress = LoanProgress.of(
      ledger.balanceService.loanStanding(ledger.account('car')),
    );
    expect(progress.nextPeriod, 8);
    await open(
      tester,
      ledger,
      ledger.transferDrafts.repay(
        'car',
        principal: 10000,
        interest: 0,
        period: progress.nextPeriod,
      ),
    );
    expect(find.text('第 8 期'), findsOneWidget);
    expect(find.text('提前還款'), findsNothing);
    final money = find.text(r'NT$', findRichText: true).evaluate().length;
    await go(tester, ['第幾期']);
    // A period is counted, not paid: the keypad says 期, not NT\$.
    expect(find.text(r'NT$', findRichText: true).evaluate().length, money);
    expect(find.text(CountUnit.periods.word), findsOneWidget);
    await type(tester, '9');
    expect(find.text('第 9 期'), findsOneWidget);
    await save(tester);
    final paid = ledger.entries.all.single;
    expect((paid.to, paid.amount, paid.loanPeriod), ('car', 10000, 9));
    // The count follows what was said, and the next draft proposes on.
    final after = LoanProgress.of(
      ledger.balanceService.loanStanding(ledger.account('car')),
    );
    expect((after.periodsPaid, after.nextPeriod), (9, 10));
  });

  testWidgets('a prepayment asks shorten, lower or neither, and the '
      'answer keeps the months', (tester) async {
    for (final (kind, payment, choice, period) in [
      ('縮短年限', 10000, LoanPrepay.shorten, 8),
      ('降低月付金', 5000, LoanPrepay.lower, 8),
      // 30,000 pays periods 8 to 10 in full.
      ('一般還款', 10000, null, 10),
    ]) {
      final ledger = book();
      await open(
        tester,
        ledger,
        ledger.transferDrafts.repay(
          'car',
          principal: 30000,
          interest: 0,
          period: 8,
        ),
      );
      expect(find.text('提前還款'), findsOneWidget);
      await save(tester);
      // Not saved until answered.
      expect(find.text('提前還款：請選縮短年限、降低月付金或一般還款'), findsOneWidget);
      expect(ledger.entries.all, isEmpty);
      await go(tester, [kind]);
      await save(tester);
      expect(ledger.entries.all.single.loanPeriod, period, reason: kind);
      final terms = ledger.loanOf('car')!;
      expect(terms.months, 12, reason: kind);
      expect(terms.prepay?.kind, choice, reason: kind);
      expect(terms.prepay?.on, choice == null ? null : today);
      expect(terms.anchor?.periods, 7);
      // 20,000 left after period 8: shortened, 2 months at 10,000;
      // lowered, the 4 months left at 5,000; neither, periods 8 to 10
      // paid, the 2 left at 10,000.
      final plan = LoanProgress.of(
        ledger.balanceService.loanStanding(ledger.account('car')),
      ).plan!;
      expect(plan.first, payment, reason: kind);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the row of accounts shows the one the entry is on: the last '
      'used first, one further on slid to', (tester) async {
    final ledger = demoLedger();
    // Where [id]'s chip stands across a sheet 360 wide.
    Rect chip(String id) => tester.getRect(find.byKey(ValueKey('account:$id')));
    await openSheet(tester, ledger, width: 360);
    final made = tester.state<ComposerState>(find.byType(Composer)).form;
    expect(made.account, made.accountChoices().first.id);
    expect(chip(made.account).left, inInclusiveRange(0, 40));
    // The last of the row, as an account never used is.
    final last = made.accountChoices().last.id;
    expect(chip(last).left, greaterThan(360));
    await openSheet(
      tester,
      ledger,
      draft: Entry(
        id: '',
        date: ledger.today,
        type: EntryType.expense,
        amount: 0,
        account: last,
      ),
      width: 360,
    );
    expect(chip(last).right, lessThanOrEqualTo(360));
    expect(chip(last).left, greaterThanOrEqualTo(0));
  });

  for (final type in [EntryType.expense, EntryType.income]) {
    testWidgets('an old ${type.name} keeps its own account in the row though '
        'archived since, and says so', (tester) async {
      final handle = tester.ensureSemantics();
      final ledger = demoLedger();
      ledger.accountCommands.addAccount(
        const Account('old', '舊錢包', AccountKind.cash, 0),
      );
      final entry = Entry(
        id: 'kept',
        date: ledger.today,
        type: type,
        amount: 120,
        account: 'old',
        category: ledger.categories
            .forEntries(income: type == EntryType.income)
            .first
            .name,
      );
      ledger.entryCommands.add(entry);
      ledger.accountCommands.updateAccount(
        ledger.account('old').copyWith(archived: true),
      );
      // Read as the one picked, for what it is.
      FinderBase<SemanticsNode> own() => find.semantics.byPredicate(
        (n) =>
            n.label.endsWith('帳戶：舊錢包，已封存') &&
            n.flagsCollection.isSelected == Tristate.isTrue,
      );
      await openSheet(tester, ledger, entry: entry, width: 360);
      await go(tester, [Words.edit]);
      expect(own(), findsOne);
      // Another picked, the way back stays.
      Future<void> press(String id) async {
        final chip = find.byKey(ValueKey('account:$id'));
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }

      await press(ledger.accounts.open.first.id);
      expect(own(), findsNothing);
      await press('old');
      expect(own(), findsOne);
      await pressSave(tester);
      expect(ledger.entries.byId('kept')!.account, 'old');
      // A new entry is not offered it.
      await openSheet(tester, ledger, type: type, width: 360);
      expect(find.byKey(const ValueKey('account:old')), findsNothing);
      handle.dispose();
    });
  }
}
