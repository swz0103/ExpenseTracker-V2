import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/app/module_pages.dart';
import 'package:expense_tracker/src/app/more_page.dart';
import 'package:expense_tracker/src/core/ledger/journal/old_shapes.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/review_messages.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/app/review_list.dart';
import 'package:expense_tracker/src/app/review_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';

/// 待檢查紀錄 (D153): every record of an old shape listed with what is
/// wrong and what to do, opened in 記一筆 with that said; put right, it
/// leaves the list; what the book step did shown to check for a while.
void main() {
  final today = day(2026, 10, 20);
  const accounts = [
    Account('bank', '銀行', AccountKind.bank, 100000),
    Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
    Account('card', '信用卡', AccountKind.card, 0),
    Account(
      missingAccountId,
      missingAccountName,
      AccountKind.bank,
      0,
      archived: true,
    ),
  ];
  final categories = [
    Category('飲食', 'food', 0xFF5C9A83),
    Category('薪水', 'salary', 0xFF2F7A65, income: true),
  ];

  Ledger book({List<AutoFix> fixes = const []}) => Ledger(
    today: today,
    accounts: accounts,
    categories: categories,
    holdings: const [],
    budgets: const [],
    recurring: const [],
    rates: const {'USD': 32},
    autoFixes: fixes,
    entries: [
      // JRN-01: US$15 of spending with no worth at home.
      entryOf(
        'bare',
        day(2026, 9, 14),
        EntryType.expense,
        1500,
        'usd',
        category: '飲食',
      ),
      // JRN-10: three instalments on a bank account.
      entryOf(
        'instal',
        day(2026, 9, 23),
        EntryType.expense,
        3000,
        'bank',
        category: '飲食',
        installments: 3,
      ),
      // JRN-09, moved by the book step: on 找不到的帳戶.
      entryOf(
        'gone',
        day(2026, 9, 22),
        EntryType.expense,
        250,
        missingAccountId,
        category: '飲食',
      ),
      // Put right by the book step on Oct 1: its worth at home given.
      entryOf(
        'fixed',
        day(2026, 9, 13),
        EntryType.expense,
        10000,
        'usd',
        category: '飲食',
        home: 3200,
      ),
      entryOf('fine', day(2026, 10, 1), EntryType.expense, 80, 'bank'),
    ],
  );

  final fixedOct1 = AutoFix(
    entry: 'fixed',
    kind: AutoFixKind.home,
    on: day(2026, 10, 1),
  );

  group('ReviewList', () {
    test('lists each old shape with its words, and what the step did', () {
      final list = ReviewList.of(book(fixes: [fixedOct1]));
      expect(
        [for (final i in list.toFix) (i.entry.id, i.problem, i.action)],
        [
          (
            'bare',
            ReviewMessages.problemOf(OldShape.foreignWithoutHome),
            ReviewMessages.actionOf(OldShape.foreignWithoutHome),
          ),
          (
            'instal',
            ReviewMessages.problemOf(OldShape.instalmentsOffCard),
            ReviewMessages.actionOf(OldShape.instalmentsOffCard),
          ),
          ('gone', ReviewMessages.movedProblem, ReviewMessages.movedAction),
        ],
      );
      expect([for (final i in list.autoFixed) i.entry.id], ['fixed']);
      expect(list.count, 4);
    });

    test('a record moved to 找不到的帳戶 says its account no longer exists, '
        'never the id the fix kept, nor whether one was kept (R112-3); '
        'the words name the account by its one name', () {
      for (final from in ['closed', null]) {
        final moved = AutoFix(
          entry: 'gone',
          kind: AutoFixKind.moved,
          on: day(2026, 10, 1),
          from: from,
        );
        final item = ReviewList.of(book(fixes: [moved])).toFix
            .singleWhere((i) => i.entry.id == 'gone');
        expect(item.problem, ReviewMessages.movedProblem);
        expect(item.problem, isNot(contains('closed')));
      }
      expect(ReviewMessages.movedProblem, startsWith('原本的帳戶已不存在'));
      expect(ReviewMessages.movedProblem, contains('「$missingAccountName」'));
    });

    test('a record put right leaves the list', () {
      final ledger = book();
      final bare = ledger.entries.byId('bare')!;
      ledger.entryCommands.replace(bare.withWorth(home: 480, received: null));
      expect(
        [for (final i in ReviewList.of(ledger).toFix) i.entry.id],
        ['instal', 'gone'],
      );
    });

    test('what the step did is shown for 30 days, then no longer', () {
      final late = AutoFix(
        entry: 'fixed',
        kind: AutoFixKind.home,
        on: day(2026, 9, 19),
      );
      expect(ReviewList.of(book(fixes: [late])).autoFixed, isEmpty);
      expect(ReviewList.of(book(fixes: [fixedOct1])).autoFixed, hasLength(1));
    });

    test('a book with nothing to look at lists nothing', () {
      final ledger = ledgerOf(
        today: today,
        entries: [entryOf('a', today, EntryType.expense, 10, 'bank')],
      );
      expect(ReviewList.of(ledger).isEmpty, isTrue);
    });
  });

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  Nav nav({ValueChanged<AppRoute>? open}) => Nav(
    open: open ?? (_) {},
    back: () {},
    compose: ({type = EntryType.expense, entry, draft}) async {},
    showEntry: (_) {},
  );

  testWidgets('the page shows each record, what is wrong and what to do; '
      'a tap opens it in 記一筆 with that said, and once put right it '
      'leaves', (tester) async {
    final ledger = book(fixes: [fixedOct1]);
    await show(tester, ReviewPage(ledger: ledger, nav: nav()));
    expect(find.text('需要您修正（3 筆）'), findsOneWidget);
    expect(find.text('已自動補上，請確認（1 筆）'), findsOneWidget);
    expect(find.text('2026/9/23 · 銀行'), findsOneWidget);
    expect(find.text('分期付款記在不是信用卡的帳戶上'), findsOneWidget);
    expect(find.text('→ 改到信用卡，或改成一次付清'), findsOneWidget);
    expect(find.text('已依當天匯率補上新台幣金額'), findsOneWidget);

    await tester.tap(find.byKey(Keys.review('instal')));
    await tester.pumpAndSettle();
    // 記一筆 opens on the record, the problem said below the form.
    expect(find.text('分期付款記在不是信用卡的帳戶上。改到信用卡，或改成一次付清。'), findsOneWidget);
    // Saved on the bank account as it is, it is paid at once: a valid
    // shape, so it leaves the list.
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    expect(ledger.entries.byId('instal')!.installments, 0);
    expect(find.text('需要您修正（2 筆）'), findsOneWidget);
    expect(find.text('2026/9/23 · 銀行'), findsNothing);
  });

  testWidgets('更多 shows the way to 待檢查紀錄 only while it lists any', (
    tester,
  ) async {
    AppRoute? opened;
    final ledger = book();
    await show(
      tester,
      MorePage(
        ledger: ledger,
        modules: ModulePages.installed(),
        book: LedgerBook(ledger),
        nav: nav(open: (r) => opened = r),
      ),
    );
    expect(find.text('3 筆舊紀錄需要您看一下'), findsOneWidget);
    await tester.tap(find.byKey(Keys.tool(ReviewMessages.title)));
    expect(opened, AppRoutes.review);

    final clean = ledgerOf(today: today);
    await show(
      tester,
      MorePage(
        ledger: clean,
        modules: ModulePages.installed(),
        book: LedgerBook(clean),
        nav: nav(),
      ),
    );
    expect(find.text(ReviewMessages.title), findsNothing);
  });
}
