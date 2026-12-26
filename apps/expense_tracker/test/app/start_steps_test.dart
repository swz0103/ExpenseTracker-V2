// UX-12: a new book starts with every account at 0 and no password; 總覽
// says what to set first, each step gone once done, and the cross closes
// them for good. A book in use shows none.
import 'package:design/components.dart' show CenterHeader;
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/backup_nudge.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/start_steps.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/messages/flow_messages.dart';
import 'package:expense_tracker/src/core/messages/start_messages.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form.dart';
import 'package:expense_tracker/src/features/accounts/ui/accounts.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_section.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:expense_tracker/src/features/overview/model/start_items.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/daily_section.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/flow_section.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/start_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart' as places;

final class _Batches implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  late OverviewSettings overview;
  late bool password;
  late List<String> opened;

  setUp(() {
    overview = OverviewSettings();
    password = false;
    opened = [];
  });

  /// A book as a new one starts: cash and a bank account at 0, nothing
  /// recorded.
  Ledger fresh() => Ledger(
    today: DateTime.utc(2026, 10, 4),
    accounts: const [
      Account('cash', '現金', AccountKind.cash, 0),
      Account('bank', '日常銀行', AccountKind.bank, 0),
    ],
    categories: const [],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Batches(),
  );

  Future<void> show(WidgetTester tester, Ledger ledger) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: StartSteps(
          ledger: ledger,
          overview: overview,
          onBalances: () => opened.add('accounts'),
          passwordSet: () => password,
          onPassword: () => opened.add('security'),
        ),
      ),
    ),
  );

  testWidgets('a new book is told to set its balances and a password, and '
      'each opens where it is set', (tester) async {
    await show(tester, fresh());
    expect(find.text(FlowWords.startBalances), findsOneWidget);
    expect(find.text(FlowWords.startPassword), findsOneWidget);
    await places.go(tester, [FlowWords.startBalances]);
    await places.go(tester, [FlowWords.startPassword]);
    expect(opened, ['accounts', 'security']);
  });

  testWidgets('a step done is gone', (tester) async {
    final ledger = fresh();
    password = true;
    await show(tester, ledger);
    expect(find.text(FlowWords.startPassword), findsNothing);
    expect(find.text(FlowWords.startBalances), findsOneWidget);
    expect(StartSteps.balancesDue(ledger), isTrue);
  });

  testWidgets('the cross closes them for good', (tester) async {
    await show(tester, fresh());
    await tester.tap(find.byTooltip(FlowWords.startClose));
    await tester.pump();
    expect(overview.startStepsClosed, isTrue);
    expect(overview.plainFields['startStepsClosed'], isTrue);
    expect(find.text(FlowWords.startBalances), findsNothing);
  });

  // R136-5: the balances step went with the first entry, whether or not
  // a balance was set; it goes once one is.
  testWidgets('the balances step stays past the first entry, until a '
      'balance is set', (tester) async {
    final ledger = fresh();
    await show(tester, ledger);
    ledger.entryCommands.add(
      Entry(
        id: 'e1',
        date: ledger.today,
        type: EntryType.expense,
        amount: 120,
        account: 'cash',
        category: '飲食',
      ),
    );
    await tester.pump();
    expect(StartSteps.balancesDue(ledger), isTrue);
    expect(find.text(FlowWords.startBalances), findsOneWidget);
    // Through 帳戶's own form, as the step opens it: the bank, with no
    // records, starts at what is typed.
    expect(
      (AccountForm(
        ledger,
        old: ledger.account('bank'),
      )..balance = '52000').save(),
      isTrue,
    );
    expect(ledger.account('bank').opening, 52000);
    await tester.pump();
    expect(StartSteps.balancesDue(ledger), isFalse);
    expect(find.text(FlowWords.startBalances), findsNothing);
  });

  // R140-2: past an account's first record, 帳戶 sets its balance with a
  // 對帳調整 dated today, its opening left at 0 (D130); that is a balance
  // set too.
  testWidgets('a balance set through 帳戶 on an account with records ends '
      'the step', (tester) async {
    final ledger = fresh();
    await show(tester, ledger);
    ledger.entryCommands.add(
      Entry(
        id: 'e1',
        date: ledger.today,
        type: EntryType.expense,
        amount: 120,
        account: 'cash',
        category: '飲食',
      ),
    );
    await tester.pump();
    expect(find.text(FlowWords.startBalances), findsOneWidget);
    final form = AccountForm(ledger, old: ledger.account('cash'))
      ..balance = '5000';
    expect(form.adjustmentAhead, isNotNull, reason: 'a 對帳調整 is written');
    expect(form.save(), isTrue);
    expect(ledger.account('cash').opening, 0);
    expect(ledger.balanceService.balance('cash'), 5000);
    await tester.pump();
    expect(StartSteps.balancesDue(ledger), isFalse);
    expect(find.text(FlowWords.startBalances), findsNothing);
  });

  test('a 對帳調整 on a card does not set a balance of money held', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('cash', '現金', AccountKind.cash, 0),
        Account('card', '卡', AccountKind.card, 0),
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Batches(),
    );
    ledger.entryCommands.add(
      Entry(
        id: 'e1',
        date: ledger.today,
        type: EntryType.expense,
        amount: 120,
        account: 'card',
        category: '飲食',
      ),
    );
    expect(
      (AccountForm(
        ledger,
        old: ledger.account('card'),
      )..balance = '300').save(),
      isTrue,
    );
    expect(ledger.entries.all.any((e) => e.isReconciliation), isTrue);
    expect(StartSteps.balancesDue(ledger), isTrue);
  });

  testWidgets('a card or a person at 0 does not keep the balances step', (
    tester,
  ) async {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('cash', '現金', AccountKind.cash, 3000),
        Account('card', '卡', AccountKind.card, 0),
        Account('amy', 'Amy', AccountKind.receivable, 0),
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    expect(StartSteps.balancesDue(ledger), isFalse);
  });

  // R136-5: a password set on 安全 left the step until 總覽 was built again.
  testWidgets('the password step goes as soon as a password is set', (
    tester,
  ) async {
    final changes = ValueNotifier(0);
    addTearDown(changes.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: StartSteps(
            ledger: fresh(),
            overview: overview,
            onBalances: () {},
            passwordSet: () => password,
            passwordChanges: changes,
            onPassword: () {},
          ),
        ),
      ),
    );
    expect(find.text(FlowWords.startPassword), findsOneWidget);
    password = true;
    changes.value++;
    await tester.pump();
    expect(find.text(FlowWords.startPassword), findsNothing);
  });

  testWidgets('a book in use has no first steps', (tester) async {
    final demo = demoLedger();
    expect(StartSteps.isNew(demo), isFalse);
    await show(tester, demo);
    expect(find.text(FlowWords.startBalances), findsNothing);
    expect(find.text(FlowWords.startPassword), findsNothing);
  });

  // N2 (2026-12-20): 開始使用 at the foot of 首頁, put together from the
  // book and the phone's backups.
  group('開始使用', () {
    Finder button(StartItem item) => find.descendant(
      of: find.byKey(ValueKey(item)),
      matching: find.byType(TextButton),
    );

    testWidgets('is the last thing on 首頁, and each button opens where it '
        'is done', (tester) async {
      Future<void> home() => places.show(
        tester,
        360,
        1,
        still: true,
        book: places.newLedger(),
        phone: places.noFolderYet,
      );
      await home();
      final card = tester.getRect(find.byType(StartSection)).top;
      final above = tester.getRect(find.byType(DailySection)).bottom;
      expect(above, lessThanOrEqualTo(card));
      // 首頁 ends with 今天 until more is asked for (2026-12-25).
      expect(find.byType(FlowSection), findsNothing);
      for (final (item, page) in [
        (StartItem.entry, find.byKey(Keys.save)),
        (StartItem.accounts, find.byType(AccountsPage)),
        (StartItem.backup, find.byType(BackupSection)),
        (StartItem.budget, find.widgetWithText(CenterHeader, '預算管理')),
      ]) {
        await home();
        expect(page, findsNothing, reason: item.name);
        await tester.tap(button(item));
        await tester.pumpAndSettle();
        expect(page, findsOneWidget, reason: item.name);
      }
    });

    testWidgets('follows the backups: a folder chosen ticks 開啟自動備份', (
      tester,
    ) async {
      late BackupSettings backup;
      await places.show(
        tester,
        360,
        1,
        still: true,
        book: places.newLedger(),
        phone: (settings) => places.noFolderYet(backup = settings),
      );
      expect(button(StartItem.backup), findsOneWidget);
      backup.phoneFolderSet('content://tree/backups', name: '備份');
      await tester.pump();
      expect(button(StartItem.backup), findsNothing);
      expect(find.text(StartWords.heading(1, 4)), findsOneWidget);
    });

    testWidgets('is not on a book in use, backed up or not', (tester) async {
      await places.show(tester, 360, 1, still: true, phone: places.noFolderYet);
      expect(find.byType(StartSection), findsNothing);
    });

    test('a folder that could not be read is not said to be none', () {
      expect(BackupNudge.backupOn(), isNull);
      final phone = places.noFolderYet(BackupSettings());
      expect(BackupNudge.backupOn(phone: phone), isFalse);
      expect(BackupNudge.backupOn(phone: phone, unread: true), isNull);
    });
  });
}
