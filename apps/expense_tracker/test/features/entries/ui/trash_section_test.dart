import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/messages/trash_messages.dart';
import 'package:expense_tracker/src/features/entries/ui/trash_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/layout_checks.dart';
import '../../../support/places.dart';

void main() {
  Future<void> show(WidgetTester tester, Ledger ledger) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: ledger,
            builder: (context, _) =>
                ListView(children: [TrashSection(ledger: ledger)]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Entry anExpense(Ledger ledger) => ledger.entries.all.firstWhere(
    (e) => e.type == EntryType.expense && e.recurring == null,
  );

  testWidgets('an empty trash says so', (tester) async {
    final ledger = demoLedger();
    expect(ledger.trash.all, isEmpty);
    await show(tester, ledger);
    expect(find.text('沒有刪除的紀錄'), findsOneWidget);
  });

  testWidgets('a deleted entry shows how long it is kept, and 放回 brings '
      'it back', (tester) async {
    final ledger = demoLedger();
    final entry = anExpense(ledger);
    final count = ledger.entries.length;
    ledger.entryCommands.remove(entry.id);
    await show(tester, ledger);

    expect(find.text('1 筆'), findsOneWidget);
    expect(find.text('保留 30 天'), findsOneWidget);
    expect(find.textContaining('還剩 30 天'), findsOneWidget);
    expect(find.textContaining(entry.title), findsWidgets);

    await go(tester, ['放回']);
    expect(ledger.trash.all, isEmpty);
    expect(ledger.entries.length, count);
    expect(find.text('已放回「${entry.title}」'), findsOneWidget);
    expect(find.text('沒有刪除的紀錄'), findsOneWidget);
  });

  testWidgets('D78: 放回 onto an account closed since asks first, and '
      'opens it again when told to', (tester) async {
    final ledger = demoLedger();
    final entry = anExpense(ledger);
    ledger.entryCommands.remove(entry.id);
    final account = ledger.account(entry.account);
    ledger.accountCommands.updateAccount(account.copyWith(archived: true));
    await show(tester, ledger);

    await go(tester, ['放回']);
    expect(find.text('「${account.name}」已封存'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(ledger.entries.byId(entry.id), isNotNull);
    expect(ledger.account(entry.account).archived, isFalse);
  });

  test('D78: what is asked before putting back what stands in the way', () {
    final spend = Trashed(
      Entry(
        id: 'o',
        date: DateTime.utc(2026, 10, 1),
        type: EntryType.expense,
        amount: 100,
        account: 'bank',
        note: '鞋子',
      ),
      DateTime.utc(2026, 10, 2),
    );
    expect(restoreQuestion(OriginalInTrash(spend))!.$3, contains('「鞋子」'));
    // D127: not asked, refused.
    expect(restoreQuestion(const OriginalGone()), isNull);
  });

  Ledger counted(DateTime today, Map<String, Duration?> deletedAgo) {
    final count = TrashClock.byDay(() => today);
    return Ledger(
      today: today,
      trashClock: count,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [
        for (final MapEntry(key: id, value: ago) in deletedAgo.entries)
          Trashed(
            Entry(
              id: id,
              date: DateTime.utc(2026, 9, 1),
              type: EntryType.expense,
              amount: 120,
              account: 'bank',
              category: '',
              note: id,
            ),
            today,
            since: ago == null ? null : (clock: count.id, at: -ago),
          ),
      ],
    );
  }

  testWidgets('the days left count down and never go below zero', (
    tester,
  ) async {
    await show(
      tester,
      counted(DateTime.utc(2026, 11, 19), {'old': const Duration(days: 40)}),
    );
    expect(find.textContaining('還剩 0 天'), findsOneWidget);
  });

  testWidgets('COR-03: the days left are the time counted since the '
      'deletion, rounded up; one restored counts from the opening', (
    tester,
  ) async {
    await show(
      tester,
      counted(DateTime.utc(2026, 11, 19), {
        'hours': const Duration(hours: 10),
        'month': const Duration(days: 29, hours: 1),
        'restored': null,
      }),
    );
    expect(find.textContaining('還剩 30 天'), findsNWidgets(2));
    expect(find.textContaining('還剩 1 天'), findsOneWidget);
  });

  testWidgets('a deleted US\$ entry reads as US\$, never as NT\$ cents '
      '(review 41 #2)', (tester) async {
    final ledger = demoLedger();
    ledger.accountCommands.addAccount(
      const Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
    );
    ledger.entryCommands.add(
      Entry(
        id: 'diner',
        date: ledger.today,
        type: EntryType.expense,
        // US$12.50, worth NT$401 that day.
        amount: 1250,
        home: 401,
        account: 'usd',
        category: '飲食日常',
        note: '早餐',
      ),
    );
    ledger.entryCommands.remove('diner');
    await show(tester, ledger);
    expect(find.text('−USD 12.50'), findsOneWidget);
    expect(find.text('1,250'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('支出 美元 12.50')),
      findsOneWidget,
      reason: 'read out in its own money',
    );
  });

  testWidgets('a row says its name, its amount and the days left whole, on a '
      'small phone with larger text too', (tester) async {
    await loadFonts();
    final ledger = demoLedger();
    final entry = anExpense(ledger);
    ledger.entryCommands.remove(entry.id);
    for (final (width, text) in [
      (360.0, 1.0),
      (320.0, 1.3),
      (320.0, 1.5),
      (360.0, 2.0),
    ]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const SizedBox());
      await show(tester, ledger);
      final where = '$width at $text';
      expect(cutShort(tester), isEmpty, reason: where);
      expect(wrapped(tester, figuresOnly: true), isEmpty, reason: where);
      expect(
        tester.getSize(find.text(entry.title)).width,
        greaterThan(40),
        reason: where,
      );
    }
  });
}
