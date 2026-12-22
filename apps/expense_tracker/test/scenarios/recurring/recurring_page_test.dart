import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:ledger_recurring/ledger_recurring.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../baseline/baseline_ledger.dart' show day, ledgerOf;
import '../../support/layout_checks.dart';
import '../../support/places.dart';
import '../../support/seeded_book.dart' show emptyBook;

/// 定期交易, with a day due that is not booked yet.
void main() {
  setUpAll(loadFonts);

  testWidgets('到期 on a day due is shown whole, at every text size', (
    tester,
  ) async {
    for (final text in [1.0, 1.5]) {
      final ledger = demoLedger();
      // Due on the 2nd, two days before the demo's today, and not booked.
      ledger.recurringCommands.saveRecurring(
        const Recurring(
          id: 'gym',
          name: '健身房',
          amount: 800,
          day: 2,
          account: 'bank',
          category: '購物休閒',
        ),
      );
      await show(tester, 360, text, book: ledger);
      await go(tester, ['更多', '定期交易']);
      expect(find.textContaining('到期 · '), findsWidgets);
      expect(cutOff(tester), isEmpty, reason: 'text ${text * 100}%');
    }
  });

  testWidgets('review 47 1: 略過 beside 入帳 lets the day due go, shown '
      'whole at 320 dp; the day can be brought back', (tester) async {
    for (final text in [1.0, 1.5]) {
      // Today 2026-10-31; only the gym, due on the 2nd, not booked.
      final ledger = emptyBook(
        recurring: [
          const Recurring(
            id: 'gym',
            name: '健身房',
            amount: 800,
            day: 2,
            account: 'bank',
            category: '娛樂',
          ),
        ],
      );
      final today = ledger.today;
      final due = DateTime.utc(today.year, today.month, 2);
      await show(tester, 320, text, book: ledger);
      await go(tester, ['更多', '定期交易']);
      expect(cutOff(tester), isEmpty, reason: 'text ${text * 100}%');
      await tester.tap(find.byKey(Keys.recurringSkip('gym', due)));
      await tester.pumpAndSettle();
      expect(ledger.recurring.byId('gym')!.skipped, {due});
      expect(
        ledger.recurringService.pendingDate(ledger.recurring.byId('gym')!),
        isNot(due),
      );
      expect(find.byKey(Keys.recurringSkip('gym', due)), findsNothing);
      expect(find.text(Words.unarchive), findsWidgets);
    }
  });

  // Today 2026-10-31: gym and rent fall due in October, the insurance
  // only in March.
  Ledger planned() => emptyBook(
    recurring: [
      const Recurring(
        id: 'gym',
        name: '健身房',
        amount: 800,
        day: 2,
        account: 'bank',
        category: '娛樂',
      ),
      const Recurring(
        id: 'rent',
        name: '房租',
        amount: 12000,
        day: 5,
        account: 'bank',
        category: '購物',
      ),
      Recurring(
        id: 'insurance',
        name: '保險',
        amount: 6000,
        day: 10,
        unit: RepeatUnit.year,
        start: DateTime.utc(2026, 3, 10),
        account: 'bank',
        category: '購物',
      ),
      const Recurring(
        id: 'pay',
        name: '薪水',
        amount: 50000,
        day: 5,
        income: true,
        account: 'bank',
        category: '薪水',
      ),
    ],
  );

  /// The recurring item's editor is open on [name].
  Finder editorOn(String name) => find.byWidgetPredicate(
    (w) => w is EditableText && w.controller.text == name,
  );

  testWidgets('全部項目 heads each side with 本月合計 (1.5-10)', (tester) async {
    await show(tester, 360, 1, book: planned());
    await go(tester, ['更多', '定期交易', '全部項目']);
    // 支出: 800 + 12,000 fall due this month, the insurance (March) not:
    // 12,800. 收入: 50,000.
    expect(find.text('3 項 · 本月合計 12,800'), findsOneWidget);
    expect(find.text('1 項 · 本月合計 50,000'), findsOneWidget);
  });

  testWidgets('a row of 全部項目 opens its item to edit (1.5-11)', (tester) async {
    await show(tester, 360, 1, book: planned());
    await go(tester, ['更多', '定期交易', '全部項目']);
    expect(editorOn('健身房'), findsNothing);
    await go(tester, ['健身房']);
    expect(editorOn('健身房'), findsOneWidget);
  });

  testWidgets('一年下來 opens each item\'s share of the year as a whole '
      'percent (review 16: percent call sites)', (tester) async {
    await show(tester, 360, 1, height: 1200, book: planned());
    await go(tester, ['更多', '定期交易', '一年下來']);
    // A year: rent 12,000 × 12 = 144,000, gym 800 × 12 = 9,600, the
    // insurance 6,000; 159,600 in all. 144,000 / 159,600 = 90.2% → 90%;
    // 9,600 / 159,600 = 6.0% → 6%; 6,000 / 159,600 = 3.76% → 4%.
    expect(find.textContaining('佔 90%'), findsOneWidget);
    expect(find.textContaining('佔 6%'), findsOneWidget);
    expect(find.textContaining('佔 4%'), findsOneWidget);
  });

  testWidgets('R81-P3: with only an item that has no rate yet, 全部項目 opens '
      'without dividing by zero', (tester) async {
    final ledger = ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 0),
        Account('usd', '美金', AccountKind.bank, 0, currency: 'USD'),
      ],
      categories: [Category('娛樂', 'other', 0xFF111111)],
      recurring: [
        Recurring(
          id: 'nf',
          name: 'Netflix',
          amount: 1500,
          day: 5,
          account: 'usd',
          category: '娛樂',
          start: DateTime.utc(2026, 1, 5),
        ),
      ],
    );
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '定期交易', '全部項目']);
    expect(tester.takeException(), isNull);
    // The item waits for a rate, and that is said (R83-4).
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text(RecurringWords.unrated(1)), findsOneWidget);
  });

  testWidgets('入帳 ahead on the nearest one books it as of today, and the '
      'day is done with', (tester) async {
    // Today 2026-10-04; due on the 6th.
    final ledger = ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: [Category('娛樂', 'other', 0xFF111111)],
      recurring: [
        Recurring(
          id: 'tv',
          name: '有線電視',
          amount: 600,
          day: 6,
          account: 'bank',
          category: '娛樂',
          start: DateTime.utc(2026, 10, 6),
        ),
      ],
    );
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '定期交易', '入帳']);
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    final booked = ledger.entries.all.single;
    expect((booked.recurring, booked.date), ('tv', day(2026, 10, 4)));
    expect(
      ledger.recurringService.nextDate(ledger.recurring.all.single),
      day(2026, 11, 6),
    );
  });
}
