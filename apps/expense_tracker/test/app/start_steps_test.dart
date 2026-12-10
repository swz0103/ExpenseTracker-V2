// UX-12: a new book starts with every account at 0 and no password; 總覽
// says what to set first, each step gone once done, and the cross closes
// them for good. A book in use shows none.
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/start_steps.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/messages/flow_messages.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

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
    await go(tester, [FlowWords.startBalances]);
    await go(tester, [FlowWords.startPassword]);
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
    ledger.accountCommands.updateAccount(
      ledger.account('bank').copyWith(opening: 52000),
    );
    await tester.pump();
    expect(StartSteps.balancesDue(ledger), isFalse);
    expect(find.text(FlowWords.startBalances), findsNothing);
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
}
