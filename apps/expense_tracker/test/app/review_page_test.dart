import 'package:design/design_system.dart' show Pill;
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/app/module_pages.dart';
import 'package:expense_tracker/src/app/more_page.dart';
import 'package:expense_tracker/src/core/ledger/review/old_shapes.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/repositories/book_settings_repository.dart';
import 'package:expense_tracker/src/core/messages/review_messages.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/app/review_list.dart';
import 'package:expense_tracker/src/app/review_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';

/// 待檢查紀錄: every record of an old shape listed with what is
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

  Ledger book({List<AutoFix> fixes = const [], List<Entry> more = const []}) =>
      Ledger(
        today: today,
        accounts: accounts,
        categories: categories,
        holdings: const [],
        budgets: const [],
        recurring: const [],
        rates: const {'USD': 32},
        settings: BookSettingsRepository(autoFixes: fixes),
        entries: [
          // US$15 of spending with no worth at home.
          entryOf(
            'bare',
            day(2026, 9, 14),
            EntryType.expense,
            1500,
            'usd',
            category: '飲食',
          ),
          // Three instalments on a bank account.
          entryOf(
            'instal',
            day(2026, 9, 23),
            EntryType.expense,
            3000,
            'bank',
            category: '飲食',
            installments: 3,
          ),
          // Moved by the book step: on 找不到的帳戶.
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
          ...more,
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
      // 更多's red count is the records to put right only.
      expect(list.count, 3);
      expect(list.toCheck, 1);
    });

    test('a record moved to 找不到的帳戶 says its account no longer exists, '
        'never the id the fix kept, nor whether one was kept; '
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
      expect(ReviewMessages.movedProblem, startsWith('原本的帳戶不在了'));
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

    group('看過了', () {
      final movedGone = AutoFix(
        entry: 'gone',
        kind: AutoFixKind.moved,
        on: day(2026, 10, 1),
        from: 'closed',
      );

      test('the records put right by themselves, seen, are muted and the '
          'red count is unchanged; a later fix of the same record is '
          'to check again', () {
        final ledger = book(fixes: [fixedOct1]);
        final list = ReviewList.of(ledger);
        expect(list.autoFixedToSee, [fixedOct1]);
        ledger.settingsCommands.markSeen(list.autoFixedToSee);
        final seen = ReviewList.of(ledger);
        expect(seen.autoFixed.single.seen, isTrue);
        expect(seen.toCheck, 0);
        expect(seen.autoFixedToSee, isEmpty);
        expect(seen.count, 3);

        final later = AutoFix(
          entry: 'fixed',
          kind: AutoFixKind.received,
          on: day(2026, 10, 5),
        );
        final again = ReviewList.of(book(fixes: [fixedOct1.asSeen, later]));
        expect(again.autoFixed.single.seen, isFalse);
        expect(again.autoFixedToSee, [later]);
      });

      test('a record moved to 找不到的帳戶, seen, stays listed, muted, and '
          'leaves the red count; a record moved later counts again', () {
        final gone2 = entryOf(
          'gone2',
          day(2026, 9, 25),
          EntryType.expense,
          90,
          missingAccountId,
          category: '飲食',
        );
        final ledger = book(fixes: [movedGone], more: [gone2]);
        final list = ReviewList.of(ledger);
        // No fix kept for gone2: nothing to mark, so it cannot be seen.
        expect(
          [for (final i in list.toFix) (i.entry.id, i.canBeSeen)],
          [
            ('bare', false),
            ('instal', false),
            ('gone', true),
            ('gone2', false),
          ],
        );
        expect(list.count, 4);
        ledger.settingsCommands.markSeen(list.toFix[2].fixes);
        final seen = ReviewList.of(ledger);
        expect(seen.toFix, hasLength(4));
        expect(seen.toFix[2].seen, isTrue);
        expect(seen.count, 3);

        // A new problem record, moved by a later step: counted again.
        final movedLater = AutoFix(
          entry: 'gone2',
          kind: AutoFixKind.moved,
          on: day(2026, 10, 9),
        );
        final later = ReviewList.of(
          book(fixes: [movedGone.asSeen, movedLater], more: [gone2]),
        );
        expect(
          [for (final i in later.toFix) i.seen],
          [false, false, true, false],
        );
        expect(later.count, 3);
      });

      test('a record still in an old shape cannot be seen: it is counted '
          'until put right', () {
        final ledger = book(fixes: [movedGone.asSeen]);
        final list = ReviewList.of(ledger);
        expect(list.count, 2);
        expect(
          [for (final i in list.toFix) i.entry.id],
          ['bare', 'instal', 'gone'],
        );
      });
    });

    test('what the step did is kept across a save of another '
        'record, made again once its record changes or goes', () {
      final ledger = book(fixes: [fixedOct1]);
      final first = ReviewList.of(ledger);
      ledger.entryCommands.add(
        entryOf('more', day(2026, 10, 2), EntryType.expense, 50, 'bank'),
      );
      final saved = ReviewList.of(ledger);
      expect(identical(saved, first), isFalse);
      expect(identical(saved.autoFixed, first.autoFixed), isTrue);
      expect(saved.toCheck, 1);

      final fixed = ledger.entries.byId('fixed')!;
      ledger.entryCommands.replace(fixed.withWorth(home: 3300, received: null));
      final changed = ReviewList.of(ledger);
      expect(identical(changed.autoFixed, first.autoFixed), isFalse);
      expect(changed.autoFixed.single.entry.home, 3300);
      expect(identical(changed.autoFixed.single.entry, fixed), isFalse);

      ledger.entryCommands.remove('fixed');
      final gone = ReviewList.of(ledger);
      expect(gone.autoFixed, isEmpty);
      expect(gone.toCheck, 0);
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
    expect(find.text('需要你修正（3 筆）'), findsOneWidget);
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
    expect(find.text('需要你修正（2 筆）'), findsOneWidget);
    expect(find.text('2026/9/23 · 銀行'), findsNothing);
  });

  testWidgets('a category no longer kept is shown once, with what is under '
      'it; made again from there, it leaves', (tester) async {
    final ledger = book(
      more: [
        for (final id in ['stray1', 'stray2'])
          entryOf(
            id,
            day(2026, 10, 2),
            EntryType.expense,
            70,
            'bank',
            category: '寵物',
          ),
      ],
    );
    await show(tester, ReviewPage(ledger: ledger, nav: nav()));
    expect(find.text('需要你修正（4 筆）'), findsOneWidget);
    expect(ReviewList.of(ledger).count, 4);
    final card = find.byKey(Keys.review('category:寵物'));
    await tester.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('支出分類「寵物」'), findsOneWidget);
    expect(find.text('用在 2 筆紀錄'), findsOneWidget);
    expect(find.text('這個分類已經不在帳本裡'), findsOneWidget);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('新增支出分類'), findsOneWidget);
    expect(find.text('封存'), findsNothing);
    await tester.tap(find.byKey(Keys.saveCategory));
    await tester.pumpAndSettle();
    expect(ledger.category('寵物').income, isFalse);
    expect(ledger.category('寵物').id, isNotEmpty);
    expect(card, findsNothing);
    expect(ReviewList.of(ledger).count, 3);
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
    expect(find.text('3 筆舊紀錄需要你看一下'), findsOneWidget);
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

  testWidgets('看過了 on the records put right by themselves, and on a '
      'record moved to 找不到的帳戶: shown muted, kept listed, and the '
      'red count of 更多 drops', (tester) async {
    final moved = AutoFix(
      entry: 'gone',
      kind: AutoFixKind.moved,
      on: day(2026, 10, 1),
    );
    final ledger = book(fixes: [moved, fixedOct1]);
    await show(tester, ReviewPage(ledger: ledger, nav: nav()));
    double opacityOf(String id) => tester
        .widget<Opacity>(
          find.descendant(
            of: find.byKey(Keys.review(id)),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;

    expect(find.byKey(Keys.reviewSeenAll), findsOneWidget);
    expect(find.byKey(Keys.reviewSeen('gone')), findsOneWidget);
    // A record in an old shape is put right, not seen.
    expect(find.byKey(Keys.reviewSeen('bare')), findsNothing);
    expect(opacityOf('fixed'), 1);

    await tester.tap(find.byKey(Keys.reviewSeenAll));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.reviewSeenAll), findsNothing);
    expect(opacityOf('fixed'), setAsideOpacity);
    expect(find.text('已自動補上，請確認（1 筆）'), findsOneWidget);

    await tester.tap(find.byKey(Keys.reviewSeen('gone')));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.reviewSeen('gone')), findsNothing);
    expect(opacityOf('gone'), setAsideOpacity);
    expect(opacityOf('bare'), 1);
    expect(find.text('需要你修正（3 筆）'), findsOneWidget);
    expect(ledger.settings.autoFixes, [moved.asSeen, fixedOct1.asSeen]);

    await show(
      tester,
      MorePage(
        ledger: ledger,
        modules: ModulePages.installed(),
        book: LedgerBook(ledger),
        nav: nav(),
      ),
    );
    expect(find.text(ReviewMessages.moreDetail(2)), findsOneWidget);
    expect(find.text(ReviewMessages.countPill(2)), findsOneWidget);
  });

  testWidgets('更多 is not red while nothing counts: it says what is left '
      'to check, then that all were looked at', (tester) async {
    final gone = entryOf(
      'gone',
      day(2026, 9, 22),
      EntryType.expense,
      250,
      missingAccountId,
      category: '飲食',
    );
    final fixed = entryOf(
      'fixed',
      day(2026, 9, 13),
      EntryType.expense,
      10000,
      'usd',
      category: '飲食',
      home: 3200,
    );
    final moved = AutoFix(
      entry: 'gone',
      kind: AutoFixKind.moved,
      on: day(2026, 10, 1),
    );
    final ledger = Ledger(
      today: today,
      accounts: accounts,
      categories: categories,
      holdings: const [],
      budgets: const [],
      recurring: const [],
      rates: const {'USD': 32},
      settings: BookSettingsRepository(autoFixes: [moved.asSeen, fixedOct1]),
      entries: [gone, fixed],
    );
    await show(
      tester,
      MorePage(
        ledger: ledger,
        modules: ModulePages.installed(),
        book: LedgerBook(ledger),
        nav: nav(),
      ),
    );
    expect(find.text(ReviewMessages.moreToCheck(1)), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(Keys.tool(ReviewMessages.title)),
        matching: find.byType(Pill),
      ),
      findsNothing,
    );

    ledger.settingsCommands.markSeen([fixedOct1]);
    await tester.pumpAndSettle();
    expect(find.text(ReviewMessages.moreAllSeen), findsOneWidget);
    expect(find.byKey(Keys.tool(ReviewMessages.title)), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(Keys.tool(ReviewMessages.title)),
        matching: find.byType(Pill),
      ),
      findsNothing,
    );
  });
}
