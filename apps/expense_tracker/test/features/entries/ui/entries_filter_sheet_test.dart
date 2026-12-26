/// Checks 篩選 on the record list: what is picked on the sheet is the
/// filter applied, 清除 and 取消 leave nothing narrowed, and a filter shows
/// just the entries of its kind, days, amounts, account and category.
library;

import 'dart:ui' show Tristate;

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/amount_messages.dart'
    show boundsReversedWords;
import 'package:expense_tracker/src/features/entries/ui/entries_filter_sheet.dart';
import 'package:expense_tracker/src/features/entries/ui/entry_filter.dart';
import 'package:flutter/material.dart';
import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  late Ledger ledger;
  setUp(() => ledger = demoLedger());

  /// Opens 篩選 over [current]; what it gives back is in the list.
  Future<List<EntryFilter?>> open(
    WidgetTester tester, [
    EntryFilter current = const EntryFilter(),
  ]) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final got = <EntryFilter?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  got.add(await showLedgerFilter(context, ledger, current)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return got;
  }

  testWidgets('a least above the most says so and is not applied, as it '
      'could only leave the list empty', (tester) async {
    final got = await open(tester);
    await tester.enterText(find.byType(TextField).first, '5000');
    await tester.enterText(find.byType(TextField).last, '100');
    await tester.pump();
    expect(find.text(boundsReversedWords), findsOneWidget);
    await go(tester, ['套用']);
    expect(got, isEmpty, reason: 'still open');
    await tester.enterText(find.byType(TextField).last, '9000');
    await tester.pump();
    expect(find.text(boundsReversedWords), findsNothing);
    await go(tester, ['套用']);
    expect((got.single!.least, got.single!.most), (5000, 9000));
  });

  testWidgets('a kind, an account, a category and bounds on the amount are '
      'applied together', (tester) async {
    final got = await open(tester);
    await go(tester, ['支出', '帳戶', '日常銀行', '分類', '居家生活']);
    await tester.enterText(find.byType(TextField).first, ' 100 ');
    await tester.enterText(find.byType(TextField).last, '5000');
    await go(tester, ['套用']);
    final filter = got.single!;
    expect(filter.kind, KindFilter.expense);
    expect(filter.account, 'bank');
    expect(filter.category, '居家生活');
    expect((filter.least, filter.most), (100, 5000));
    expect(filter.range, isNull);
    expect(filter.count, 4);
    expect(filter.amountLabel, '金額 100–5,000');
  });

  testWidgets('ENT-09: bounds are read as typed, and one that is not an '
      'amount is said so, not dropped', (tester) async {
    final got = await open(tester);
    await tester.enterText(find.byType(TextField).first, '1,000');
    await tester.enterText(find.byType(TextField).last, '12.5');
    await tester.pump();
    expect(find.text('小數位數比這個幣別多'), findsOneWidget);
    await go(tester, ['套用']);
    // Still open: nothing applied with the upper bound silently unset.
    expect(got, isEmpty);
    await tester.enterText(find.byType(TextField).last, '5,000');
    await tester.pump();
    await go(tester, ['套用']);
    expect((got.single!.least, got.single!.most), (1000, 5000));
  });

  testWidgets('the account and category chosen are shown and can be put '
      'back to all', (tester) async {
    final got = await open(
      tester,
      const EntryFilter(account: 'bank', category: '居家生活'),
    );
    expect(find.text('日常銀行'), findsOneWidget);
    expect(find.text('居家生活'), findsOneWidget);
    await tester.tap(find.byTooltip('改回全部帳戶'));
    await tester.tap(find.byTooltip('改回全部分類'));
    await tester.pumpAndSettle();
    await go(tester, ['套用']);
    expect(got.single!.count, 0);
  });

  testWidgets('近 7 天 ends today and starts six days before', (tester) async {
    final got = await open(tester);
    await go(tester, ['近 7 天', '套用']);
    final range = got.single!.range!;
    expect(range.end, DateTime.utc(2026, 10, 4));
    expect(range.start, DateTime.utc(2026, 9, 28));
  });

  // Run under TZ=America/New_York by CI as well: clocks went forward on
  // Sunday 8 March 2026, so a local midnight less six days of hours
  // fell on 3 March 23:00.
  testWidgets('近 7 天 and 近 30 天 step by calendar days across a change '
      'of the clocks', (tester) async {
    ledger = demoLedger(today: DateTime.utc(2026, 3, 10));
    final got = await open(tester);
    await go(tester, ['近 7 天', '套用']);
    // 10 March less 6 days = 4 March.
    expect(got.single!.range!.start, DateTime.utc(2026, 3, 4));
    expect(got.single!.range!.end, DateTime.utc(2026, 3, 10));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await go(tester, ['近 30 天', '套用']);
    // 10 March less 9 days is 1 March; 20 more back in a 28-day
    // February is 9 February.
    expect(got.last!.range!.start, DateTime.utc(2026, 2, 9));
  });

  testWidgets('a quick span opened again is shown chosen, and 依月份 lets it '
      'go', (tester) async {
    final thirty = DateTimeRange(
      start: DateTime(2026, 9, 5),
      end: DateTime(2026, 10, 4),
    );
    final got = await open(tester, EntryFilter(range: thirty));
    final semantics = tester.ensureSemantics();
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('近 30 天'))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    semantics.dispose();
    await go(tester, ['依月份', '套用']);
    expect(got.single!.range, isNull);
  });

  testWidgets('自訂 picks days on the calendar and shows them on the sheet', (
    tester,
  ) async {
    final got = await open(tester);
    await go(tester, ['自訂', '上月', Words.done]);
    expect(find.text('9/1 – 9/30'), findsOneWidget);
    await go(tester, ['套用']);
    final range = got.single!.range!;
    expect(
      (range.start, range.end),
      (DateTime.utc(2026, 9), DateTime.utc(2026, 9, 30)),
    );
  });

  testWidgets('清除 sets everything back to all', (tester) async {
    final got = await open(
      tester,
      EntryFilter(
        kind: KindFilter.income,
        account: 'bank',
        category: '居家生活',
        range: DateTimeRange(
          start: DateTime(2026, 9),
          end: DateTime(2026, 9, 3),
        ),
        least: 5,
        most: 9,
      ),
    );
    expect(find.text('5'), findsOneWidget);
    await go(tester, ['清除篩選', '套用']);
    final filter = got.single!;
    expect(filter.count, 0);
    expect(filter.least, isNull);
  });

  testWidgets('取消 gives no filter back', (tester) async {
    final got = await open(tester);
    await go(tester, ['收入', '取消']);
    expect(got, [null]);
  });

  group('a filter shows', () {
    final day = DateTime.utc(2026, 10, 4);
    Entry e(
      EntryType type, {
      int amount = 100,
      String account = 'bank',
      String category = '居家生活',
      String? to,
      DateTime? date,
      List<(String, int)> parts = const [],
    }) => Entry(
      id: 'x',
      date: date ?? day,
      type: type,
      amount: amount,
      account: account,
      category: category,
      to: to,
      holding: type == EntryType.dividend ? '2330' : null,
      parts: parts,
    );

    test('only entries of its kind; dividends count as income', () {
      final spend = e(EntryType.expense);
      final paid = e(EntryType.dividend);
      final moved = e(EntryType.transfer, category: '', to: 'cash');
      expect(KindFilter.income.shows(ledger.accounts, paid), isTrue);
      expect(KindFilter.income.shows(ledger.accounts, spend), isFalse);
      expect(KindFilter.investment.shows(ledger.accounts, paid), isTrue);
      expect(KindFilter.transfer.shows(ledger.accounts, moved), isTrue);
      expect(KindFilter.all.shows(ledger.accounts, moved), isTrue);
    });

    test('信用卡: what is spent on a card, and what is paid to it', () {
      final paid = e(EntryType.transfer, category: '', to: 'card');
      expect(
        KindFilter.card.shows(
          ledger.accounts,
          e(EntryType.expense, account: 'card'),
        ),
        isTrue,
      );
      expect(KindFilter.card.shows(ledger.accounts, paid), isTrue);
      expect(
        KindFilter.card.shows(ledger.accounts, e(EntryType.expense)),
        isFalse,
      );
    });

    test('only days inside its span, whatever the hour', () {
      final filter = EntryFilter(
        range: DateTimeRange(
          start: DateTime(2026, 10, 1),
          end: DateTime(2026, 10, 3),
        ),
      );
      final ledger = demoLedger();
      expect(
        filter.shows(
          ledger.accounts,
          ledger.categories,
          e(EntryType.expense, date: DateTime.utc(2026, 10, 3, 23)),
        ),
        isTrue,
      );
      expect(
        filter.shows(ledger.accounts, ledger.categories, e(EntryType.expense)),
        isFalse,
      );
      expect(
        filter.shows(
          ledger.accounts,
          ledger.categories,
          e(EntryType.expense, date: DateTime.utc(2026, 9, 30)),
        ),
        isFalse,
      );
    });

    test('amounts within its bounds only', () {
      final ledger = demoLedger();
      const filter = EntryFilter(least: 100, most: 200);
      expect(
        filter.shows(
          ledger.accounts,
          ledger.categories,
          e(EntryType.expense, amount: 99),
        ),
        isFalse,
      );
      expect(
        filter.shows(
          ledger.accounts,
          ledger.categories,
          e(EntryType.expense, amount: 200),
        ),
        isTrue,
      );
      expect(
        filter.shows(
          ledger.accounts,
          ledger.categories,
          e(EntryType.expense, amount: 201),
        ),
        isFalse,
      );
      expect(const EntryFilter(least: 3).amountLabel, '金額 3 以上');
      expect(const EntryFilter(most: 3).amountLabel, '金額 3 以下');
      expect(const EntryFilter().amountLabel, '');
    });

    test('ENT-09: a foreign entry is compared by its worth in NT\$', () {
      final ledger = demoLedger();
      const filter = EntryFilter(most: 5000);
      // US$80.00 is 8,000 cents but NT$2,560 at 32: under NT$5,000.
      final dollars = Entry(
        id: 'usd',
        date: day,
        type: EntryType.expense,
        amount: 8000,
        account: 'usd',
        category: '居家生活',
        home: 2560,
      );
      expect(filter.shows(ledger.accounts, ledger.categories, dollars), isTrue);
      // ...and not over NT$3,000, though 8,000 cents is.
      expect(
        const EntryFilter(least: 3000)
            .shows(ledger.accounts, ledger.categories, dollars),
        isFalse,
      );
    });

    test('money into its account as well as out of it', () {
      final ledger = demoLedger();
      const filter = EntryFilter(account: 'cash');
      expect(
        filter.shows(
          ledger.accounts,
          ledger.categories,
          e(EntryType.transfer, category: '', to: 'cash'),
        ),
        isTrue,
      );
      expect(
        filter.shows(ledger.accounts, ledger.categories, e(EntryType.expense)),
        isFalse,
      );
    });

    test('its category, and a split part in it', () {
      final ledger = demoLedger();
      const filter = EntryFilter(category: '飲食日常');
      expect(
        filter.shows(ledger.accounts, ledger.categories, e(EntryType.expense)),
        isFalse,
      );
      expect(
        filter.shows(
          ledger.accounts,
          ledger.categories,
          e(EntryType.expense, parts: const [('居家生活', 60), ('飲食日常', 40)]),
        ),
        isTrue,
      );
    });

    test('each narrowing taken away on its own', () {
      final full = EntryFilter(
        kind: KindFilter.expense,
        account: 'bank',
        category: '居家生活',
        range: DateTimeRange(start: DateTime(2026), end: DateTime(2026, 2)),
        least: 1,
        most: 2,
      );
      expect(full.count, 5);
      expect(full.withoutAccount().account, isNull);
      expect(full.withoutAccount().count, 4);
      expect(full.withoutCategory().category, isNull);
      expect(full.withoutRange().range, isNull);
      expect(full.withoutAmounts().boundsAmount, isFalse);
      expect(full.withKind(KindFilter.all).count, 4);
      expect(full.countBesideKind, 4);
      expect(full.withKind(KindFilter.all).countBesideKind, 4);
    });
  });

  test('a split part in a subcategory of the one filtered to (D54)', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: [
        Category('飲食', 'food', 0xFF111111),
        Category('早餐', 'food', 0xFF111111, parent: '飲食'),
      ],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    const filter = EntryFilter(category: '飲食');
    final split = Entry(
      id: 'x',
      date: DateTime.utc(2026, 10, 4),
      type: EntryType.expense,
      amount: 100,
      account: 'bank',
      category: '交通',
      parts: const [('交通', 60), ('早餐', 40)],
    );
    expect(filter.shows(ledger.accounts, ledger.categories, split), isTrue);
  });
}
