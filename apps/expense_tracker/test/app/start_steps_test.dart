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

  testWidgets('a book in use has no first steps', (tester) async {
    final demo = demoLedger();
    expect(StartSteps.isNew(demo), isFalse);
    await show(tester, demo);
    expect(find.text(FlowWords.startBalances), findsNothing);
    expect(find.text(FlowWords.startPassword), findsNothing);
  });
}
