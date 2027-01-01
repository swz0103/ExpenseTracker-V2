/// Checks the account form: a new account is kept with the kind, mark,
/// colour, currency and days chosen; an account in use is archived once
/// what is left in it is moved, and brought back; one never used is
/// deleted. Each is told with 復原 and not asked first, unless
/// deleted entries still name the account: those go for good, so it asks.
library;

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/validation_messages.dart'
    show lateMonthDayHint, negativeOpeningWords;
import 'package:expense_tracker/src/core/widgets/icons.dart';
import 'package:expense_tracker/src/features/accounts/forms/account_editor.dart';
import 'package:expense_tracker/src/features/accounts/model/settlement.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/src/core/messages/validation_messages.dart'
    show LoanFormWords;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/keys_typed.dart';
import '../../../support/places.dart';

void main() {
  late Ledger ledger;
  late List<bool> gone;
  setUp(() {
    ledger = demoLedger();
    gone = [];
  });

  /// Opens the account form, for [account] when given.
  Future<void> open(WidgetTester tester, {Account? account}) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => gone.add(
                await editAccount(context, ledger, account: account),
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

  Account added(int before) => ledger.accounts.all.skip(before).single;

  testWidgets('儲存 with no name says so above the button', (tester) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await go(tester, ['儲存']);
    expect(find.text('請輸入帳戶名稱'), findsOneWidget);
    expect(ledger.accounts.all, hasLength(count));
    // Typing a name takes the message away.
    await tester.enterText(find.byType(TextField).first, '撲滿');
    await tester.pumpAndSettle();
    expect(find.text('請輸入帳戶名稱'), findsNothing);
  });

  testWidgets('a bank account keeps its own broker discount', (tester) async {
    final bank = ledger.accounts.all.firstWhere(
      (a) => a.kind == AccountKind.bank && !a.foreign,
    );
    await open(tester, account: bank);
    await typeIn(tester, find.byKey(Keys.accountDiscount), '28');
    // Twenty-eight 折 is no discount: said under the field, not kept.
    expect(find.text('28 折'), findsOneWidget);
    expect(find.text('折扣要大於 0、最多 1（不打折），例如 6 折或 0.6'), findsOneWidget);
    // The keys have no 折: a number past 1 is one in it.
    await typeIn(tester, find.byKey(Keys.accountDiscount), '2.8');
    expect(find.text('2.8 折'), findsOneWidget);
    await go(tester, ['儲存']);
    expect(ledger.account(bank.id).brokerDiscount, 2800);
  });

  testWidgets('a new cash or bank account asks no broker discount '
      'until it is said to be a broker\'s account', (tester) async {
    await open(tester);
    // A new account opens as 銀行: no field about stocks on it.
    expect(find.byKey(Keys.accountDiscount), findsNothing);
    expect(find.text('券商手續費折扣'), findsNothing);
    await go(tester, ['現金']);
    expect(find.byKey(Keys.accountDiscount), findsNothing);
    await tester.tap(find.byKey(Keys.accountBroker));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.accountDiscount), findsOneWidget);
  });

  testWidgets('an account that has traded shows its discount', (tester) async {
    final traded = {
      for (final e in ledger.entries.all)
        if (e.isInvestment) e.account,
    };
    final broker = ledger.accounts.all.firstWhere(
      (a) => traded.contains(a.id) && !a.foreign,
    );
    await open(tester, account: broker);
    expect(find.byKey(Keys.accountDiscount), findsOneWidget);
  });

  testWidgets('a card has no broker discount to set', (tester) async {
    final card = ledger.accounts.all.firstWhere(
      (a) => a.kind == AccountKind.card,
    );
    await open(tester, account: card);
    expect(find.byKey(Keys.accountDiscount), findsNothing);
  });

  testWidgets('a card is kept with its days, limit, mark and colour', (
    tester,
  ) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '旅遊卡');
    await go(tester, ['信用卡', '圖示：鑽石', '結帳日', '20', '繳款日', '^5']);
    // 信用額度, then 卡號末四碼: digits alone, parted by four.
    await typeIn(tester, find.byKey(Keys.accountLimit), '80000');
    expect(find.text('80,000'), findsOneWidget);
    await typeIn(tester, find.byKey(Keys.accountLastFour), '00125678');
    expect(find.text('0012、5678'), findsOneWidget);
    await go(tester, ['卡片顏色']);
    // The first colour after 預設.
    await tester.tap(find.byType(SwatchButton).at(1));
    await tester.pumpAndSettle();
    await go(tester, ['計入資產與淨資產', '儲存']);
    final card = added(count);
    expect(
      (card.name, card.kind, card.icon, card.closingDay, card.dueDay),
      ('旅遊卡', AccountKind.card, 'diamond', 20, 5),
    );
    expect((card.limit, card.lastFour), (80000, '0012'));
    expect(card.moreFours, ['5678']);
    expect(card.color, isNotNull);
    expect(card.inNetWorth, isFalse);
    expect(gone, [false]);
  });

  testWidgets('a card that owes something asks how much the last bill '
      'asks, the rest being for the next', (tester) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '新卡');
    await go(tester, ['信用卡']);
    // Nothing owed, nothing to ask.
    expect(find.byKey(Keys.accountBill), findsNothing);
    await typeIn(tester, find.byKey(Keys.accountBalance), '5000');
    expect(find.byKey(Keys.accountBill), findsOneWidget);
    expect(find.textContaining('結帳的帳單還沒繳的，其餘算未出帳'), findsOneWidget);
    await typeIn(tester, find.byKey(Keys.accountBill), '5001');
    expect(find.text('要在 0 到 5,000 之間'), findsOneWidget);
    await typeIn(tester, find.byKey(Keys.accountBill), '1200');
    await go(tester, ['儲存']);
    final card = added(count);
    expect(card.opening, -5000);
    expect(card.unbilledOpening, (owed: 3800, on: ledger.today));
    expect(ledger.statementService.statementDue(card), 1200);
  });

  for (final dark in [false, true]) {
    testWidgets("卡片顏色 has the kind's own colour once, chosen while none "
        'other is, ${dark ? 'dark' : 'light'}', (tester) async {
      Shade.show(dark: dark);
      addTearDown(() => Shade.show(dark: false));
      await open(tester);
      await go(tester, ['銀行', '卡片顏色']);
      final swatches = tester
          .widgetList<SwatchButton>(find.byType(SwatchButton))
          .toList();
      final colours = [for (final s in swatches) s.color.toARGB32()];
      expect(colours.toSet(), hasLength(colours.length));
      expect(colours, hasLength(AppColors.categoryColors.length));
      expect([for (final s in swatches) s.selected].indexOf(true), 0);
      expect(swatches.where((s) => s.selected), hasLength(1));
    });
  }

  testWidgets('a card closing at the month end is kept with the days of '
      '29 to 31, and the picker says what a short month does', (tester) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '月底卡');
    await go(tester, ['信用卡', '結帳日']);
    expect(find.text(lateMonthDayHint), findsOneWidget);
    await go(tester, ['30', '繳款日', '31']);
    await go(tester, ['儲存']);
    final card = added(count);
    expect((card.closingDay, card.dueDay), (30, 31));
  });

  testWidgets('a foreign account is kept in its currency, from the whole '
      'list', (tester) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '英鎊戶');
    await go(tester, ['更多', 'GBP']);
    expect(find.text('GBP'), findsOneWidget);
    await go(tester, ['儲存']);
    expect(added(count).currency, 'GBP');
  });

  testWidgets('a mark from the whole set is kept, the default colour back', (
    tester,
  ) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '撲滿');
    await go(tester, ['現金', '更多圖示', '寶箱']);
    // The mark picked from the set takes the last place in the row.
    expect(find.bySemanticsLabel('圖示：寶箱'), findsOneWidget);
    await go(tester, ['卡片顏色', '預設', '儲存']);
    final kept = added(count);
    expect((kept.kind, accountIconName(kept.icon!)), (AccountKind.cash, '寶箱'));
    expect(kept.color, isNull);
  });

  testWidgets('an account with money left is settled into another, then '
      'archived', (tester) async {
    final bank = ledger.account('bank');
    final left = ledger.balanceService.balance('bank');
    final cash = ledger.balanceService.balance('cash');
    await open(tester, account: bank);
    expect(find.text('編輯帳戶'), findsOneWidget);
    await go(tester, ['結清封存']);
    expect(find.text('餘額轉到哪個帳戶'), findsOneWidget);
    await go(tester, ['隨身現金']);
    expect(ledger.account('bank').archived, isTrue);
    expect(ledger.balanceService.balance('bank'), 0);
    expect(ledger.balanceService.balance('cash'), cash + left);
    expect(gone, [true]);
    // 復原: open again, the money back where it was, nothing in the trash.
    final entries = ledger.entries.length;
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.account('bank').archived, isFalse);
    expect(ledger.balanceService.balance('bank'), left);
    expect(ledger.balanceService.balance('cash'), cash);
    expect(ledger.entries.length, entries - 1);
    expect(ledger.trash.all, isEmpty);
  });

  testWidgets('with an entry dated ahead, the settlement is planned for its '
      'day and today\'s balance is left as it is', (tester) async {
    final ahead = ledger.today.add(const Duration(days: 3));
    ledger.entryCommands.add(
      Entry(
        id: 'ahead',
        date: ahead,
        type: EntryType.expense,
        amount: 800,
        account: 'bank',
        category: '飲食',
      ),
    );
    final today = ledger.balanceService.balance('bank');
    await open(tester, account: ledger.account('bank'));
    await go(tester, ['結清封存', '隨身現金']);
    expect(ledger.account('bank').archived, isTrue);
    // The newest of the account's entries: written after the one ahead.
    final settled = ledger.balanceService.entriesOf('bank').first;
    expect((settled.type, settled.date), (EntryType.transfer, ahead));
    expect(ledger.balanceService.balance('bank'), today);
    expect(ledger.balanceService.finalBalance('bank'), 0);
  });

  testWidgets('choosing nowhere to move the money leaves the account open', (
    tester,
  ) async {
    await open(tester, account: ledger.account('bank'));
    await go(tester, ['結清封存']);
    // The phone's back, from the list of accounts.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(ledger.account('bank').archived, isFalse);
  });

  testWidgets('an archived account is brought back', (tester) async {
    final bank = ledger.account('bank');
    ledger.entryCommands.add(
      settlementOf(ledger.balanceService, bank, 'cash', id: 'settling'),
    );
    ledger.accountCommands.updateAccount(
      ledger.account('bank').copyWith(archived: true),
    );
    await open(tester, account: ledger.account('bank'));
    await go(tester, ['恢復']);
    expect(ledger.account('bank').archived, isFalse);
    expect(gone, [false]);
  });

  testWidgets('an account never used is deleted at once, with 復原', (
    tester,
  ) async {
    const spare = Account('spare', '備用金', AccountKind.cash, 0);
    ledger.accountCommands.addAccount(spare);
    final place = ledger.accounts.all.indexWhere((a) => a.id == 'spare');
    await open(tester, account: spare);
    await go(tester, ['刪除']);
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(ledger.accounts.contains('spare'), isFalse);
    expect(gone, [true]);
    expect(find.text('已刪除「備用金」'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.accounts.all.indexWhere((a) => a.id == 'spare'), place);
  });

  testWidgets('an account deleted entries still name is asked about first, '
      'and told without 復原', (tester) async {
    const spare = Account('spare', '備用金', AccountKind.cash, 0);
    ledger.accountCommands.addAccount(spare);
    final lunch = Entry(
      id: 'lunch',
      date: ledger.today,
      type: EntryType.expense,
      amount: 90,
      account: 'spare',
      category: '飲食',
    );
    ledger.entryCommands.add(lunch);
    ledger.entryCommands.remove('lunch');
    await open(tester, account: ledger.account('spare'));
    await go(tester, ['刪除']);
    expect(find.text('刪除「備用金」？'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(ledger.accounts.contains('spare'), isFalse);
    expect(ledger.trash.all.where((t) => t.entry.id == 'lunch'), isEmpty);
    expect(find.text('已刪除「備用金」'), findsOneWidget);
    expect(find.byKey(Keys.snack('復原')), findsNothing);
  });

  testWidgets('a new account below zero is asked about before it is kept', (
    tester,
  ) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '透支戶');
    await typeIn(tester, find.byKey(Keys.accountBalance), '±5000');
    expect(find.text('−5,000'), findsOneWidget);
    await go(tester, ['儲存']);
    expect(find.text(negativeOpeningWords), findsOneWidget);
    await go(tester, [Words.cancel]);
    expect(ledger.accounts.all, hasLength(count), reason: 'not kept');
    await go(tester, ['儲存']);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(added(count).opening, -5000);
  });

  testWidgets('a balance typed on an account is kept', (tester) async {
    await open(tester, account: ledger.account('cash'));
    await typeIn(tester, find.byKey(Keys.accountBalance), '2500');
    await go(tester, ['儲存']);
    expect(ledger.balanceService.balance('cash'), 2500);
  });

  testWidgets('a balance that is no amount in the currency picked after is '
      'said under it, and the account not kept', (tester) async {
    final count = ledger.accounts.all.length;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '美元戶');
    await go(tester, ['USD']);
    await typeIn(tester, find.byKey(Keys.accountBalance), '1000.5');
    expect(find.text('1,000.50'), findsOneWidget);
    await go(tester, ['JPY']);
    // Under the field as typed, and above 儲存 once pressed.
    expect(find.text('小數位數比這個幣別多'), findsOneWidget);
    await go(tester, ['儲存']);
    expect(find.text('小數位數比這個幣別多'), findsNWidgets(2));
    expect(ledger.accounts.all, hasLength(count));
  });

  testWidgets('no number of the form brings up the phone\'s keyboard', (
    tester,
  ) async {
    await open(tester);
    await go(tester, ['信用卡']);
    for (final key in [
      Keys.accountBalance,
      Keys.accountLimit,
      Keys.accountLastFour,
    ]) {
      await typeIn(tester, find.byKey(key), '12', keep: false);
      for (final field in tester.widgetList<EditableText>(
        find.byType(EditableText),
      )) {
        if (!field.focusNode.hasFocus) continue;
        expect(field.keyboardType, TextInputType.none, reason: '$key');
      }
      await tester.tap(
        find.byKey(
          key == Keys.accountLastFour
              ? Keys.pad(Words.done)
              : Keys.calc(Words.done),
        ),
      );
      await tester.pumpAndSettle();
    }
  });

  testWidgets('an account with records keeps its kind, and says why', (
    tester,
  ) async {
    await open(tester, account: ledger.account('cash'));
    expect(find.text('已有紀錄的帳戶不能改類型'), findsOneWidget);
    // The other kinds are shown but cannot be pressed.
    expect(
      tester.widget<ChoicePill>(find.widgetWithText(ChoicePill, '信用卡')).onTap,
      isNull,
    );
    await go(tester, ['儲存']);
    expect(ledger.account('cash').kind, AccountKind.cash);
  });

  testWidgets('an account nothing names starts over as the kind picked, '
      'asked first', (tester) async {
    ledger.accountCommands.addAccount(
      const Account('new', '新帳戶', AccountKind.bank, 700),
    );
    await open(tester, account: ledger.account('new'));
    expect(find.text('已有紀錄的帳戶不能改類型'), findsNothing);
    await go(tester, ['信用卡', '改類型', '儲存']);
    expect(ledger.account('new').kind, AccountKind.card);
    expect(ledger.balanceService.balance('new'), 0);
  });

  testWidgets('已繳期數 is typed, or 剩餘期數 instead, and kept '
      'with the loan\'s terms', (tester) async {
    await open(tester, account: ledger.account('car-loan'));
    await go(tester, ['推算']);
    await tester.enterText(find.byType(TextField).last, '');
    await tester.tap(find.byKey(Keys.pad('5')));
    await go(tester, [Words.done]);
    expect(find.text('5 期'), findsOneWidget);
    // The same count as the periods left; closed without 完成, it is
    // still the periods paid.
    await go(tester, ['5 期', LoanFormWords.leftWay]);
    final field = find.byType(TextField).last;
    expect(tester.widget<TextField>(field).controller!.text, '55');
    await go(tester, [Words.cancel]);
    expect(find.text(LoanFormWords.periodsPaid), findsOneWidget);
    expect(find.text('5 期'), findsOneWidget);
    await go(tester, ['5 期', LoanFormWords.leftWay]);
    await tester.enterText(find.byType(TextField).last, '50');
    await go(tester, [Words.done]);
    expect(find.text(LoanFormWords.periodsLeft), findsOneWidget);
    expect(find.text('50 期'), findsOneWidget);
    await go(tester, ['儲存']);
    expect(ledger.loanOf('car-loan')?.anchor, (
      periods: 10,
      asOf: ledger.today,
    ));
  });
}
