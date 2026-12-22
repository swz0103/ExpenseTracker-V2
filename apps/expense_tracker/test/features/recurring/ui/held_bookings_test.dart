import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/recurring/ui/held_bookings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// D61: what the automatic booking left is asked once, then booked each
/// on its day.
void main() {
  Ledger book() => Ledger(
    today: DateTime.utc(2026, 11, 13),
    accounts: const [Account('bank', '銀行', AccountKind.bank, 500000)],
    categories: [Category('居家', 'home', 0xFF5B8DB0)],
    entries: [
      Entry(
        id: 'aug',
        date: DateTime.utc(2026, 8, 1),
        type: EntryType.expense,
        amount: 15000,
        account: 'bank',
        category: '居家',
        recurring: 'rent',
      ),
    ],
    holdings: const [],
    budgets: const [],
    recurring: [
      Recurring(
        id: 'rent',
        name: '房租',
        amount: 15000,
        day: 1,
        account: 'bank',
        category: '居家',
        auto: true,
        start: DateTime.utc(2026, 1, 1),
      ),
    ],
  );

  Future<BuildContext> host(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    return context;
  }

  testWidgets('more than one day waiting is asked, then booked; not asked '
      'again', (tester) async {
    final ledger = book();
    final due = ledger.recurringCommands.bookDue();
    final context = await host(tester);

    final notices = <String>[];
    Future<void> notice(String title, String text) async => notices.add(title);
    final told = HeldBookings(notice: notice);

    final asking = told.tell(
      context,
      ledger.recurringCommands,
      due.booked,
      due.held,
    );
    await tester.pumpAndSettle();
    expect(find.text('有定期交易多期尚未入帳'), findsOneWidget);
    expect(find.textContaining('「房租」3 期（9/1–11/1）'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    await asking;
    // August was booked; September to November now too.
    expect(ledger.entries.length, 4);
    expect(find.text('已記下 3 筆定期交易'), findsOneWidget);
    expect(notices, isEmpty);

    // The same days are not asked about twice.
    await told.tell(context, ledger.recurringCommands, 0, due.held);
    await tester.pumpAndSettle();
    expect(find.text('有定期交易多期尚未入帳'), findsNothing);
  });

  testWidgets('what cannot be booked by itself is told once', (tester) async {
    final ledger = book();
    final context = await host(tester);
    final notices = <String>[];
    await HeldBookings(
      notice: (title, text) async => notices.add('$title|$text'),
    ).tell(context, ledger.recurringCommands, 1, [
      HeldBooking(ledger.recurring.all.single, [
        DateTime.utc(2026, 11, 1),
      ], closed: true),
    ]);
    await tester.pump();
    expect(find.text('已自動記下 1 筆定期交易'), findsOneWidget);
    expect(notices, ['定期交易未自動入帳|「房租」的帳戶已封存，11/1 起沒有自動入帳']);
  });

  testWidgets('R95-4: 全部略過 lets every day asked about go', (tester) async {
    final ledger = book();
    final due = ledger.recurringCommands.bookDue();
    final context = await host(tester);
    final asking = HeldBookings(notice: (title, text) async {})
        .tell(context, ledger.recurringCommands, due.booked, due.held);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.heldSkipAll));
    await tester.pumpAndSettle();
    await asking;
    expect(ledger.entries.length, 1);
    expect(ledger.recurring.all.single.skipped, {
      DateTime.utc(2026, 9, 1),
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 11, 1),
    });
    expect(ledger.recurringService.due, isEmpty);
    expect(find.text('已略過 3 期，可在「定期交易」恢復'), findsOneWidget);
  });

  testWidgets('R95-4: a daily item with 550 days waiting says it books 62 at '
      'once, and how many are left', (tester) async {
    final ledger = Ledger(
      today: DateTime.utc(2026, 12, 2),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 500000)],
      categories: [Category('居家', 'home', 0xFF5B8DB0)],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: [
        Recurring(
          id: 'tea',
          name: '早餐',
          amount: 50,
          day: 1,
          unit: RepeatUnit.day,
          account: 'bank',
          category: '居家',
          auto: true,
          start: DateTime.utc(2025, 6, 1),
          firstDue: DateTime.utc(2025, 6, 1),
        ),
      ],
    );
    final due = ledger.recurringCommands.bookDue();
    expect(due.held.single.days, hasLength(550));
    final context = await host(tester);
    final asking = HeldBookings(notice: (title, text) async {}).tell(
      context,
      ledger.recurringCommands,
      due.booked,
      due.held,
      today: ledger.today,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('「早餐」550 期（2025/6/1–12/2）'), findsOneWidget);
    expect(find.textContaining('每項一次最多記 62 期'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    await asking;
    expect(ledger.entries.length, 62);
    expect(find.text('已記下 62 筆定期交易，還有 488 期下次開啟時再問'), findsOneWidget);
  });
}
