import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/messages/trash_messages.dart';
import 'package:expense_tracker/src/features/entries/ui/trash_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

  testWidgets('the days left count down and never go below zero', (
    tester,
  ) async {
    final today = DateTime.utc(2026, 11, 19);
    final ledger = Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [
        Trashed(
          Entry(
            id: 'old',
            date: DateTime.utc(2026, 9, 1),
            type: EntryType.expense,
            amount: 120,
            account: 'bank',
            category: '',
            note: '早就刪了',
          ),
          today.subtract(const Duration(days: 40)),
        ),
      ],
    );
    await show(tester, ledger);
    expect(find.textContaining('還剩 0 天'), findsOneWidget);
  });

  testWidgets('review 130 #2: one deleted on a day the clock said ahead '
      'shows all the days it is still kept', (tester) async {
    final today = DateTime.utc(2026, 11, 19);
    final ledger = Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [
        Trashed(
          Entry(
            id: 'ahead',
            date: DateTime.utc(2026, 11, 1),
            type: EntryType.expense,
            amount: 120,
            account: 'bank',
            category: '',
            note: '時鐘快時刪的',
          ),
          today.add(const Duration(days: 10)),
        ),
      ],
    );
    await show(tester, ledger);
    expect(find.textContaining('還剩 40 天'), findsOneWidget);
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
}
