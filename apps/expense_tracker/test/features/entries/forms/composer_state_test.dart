/// Checks what the composer keeps: a spending written on it is recorded
/// with the amount, category and account chosen, split over categories
/// when split; a form put aside comes back the next time; an entry looked
/// at is changed or deleted; a refund and a lending are recorded as such.
library;

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/problem_messages.dart'
    show describeProblem;
import 'package:expense_tracker/src/app/composer_editors.dart';
import 'package:expense_tracker/src/features/entries/forms/choice_strip.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart'
    show AmountHero, ChoiceStripItem, EntryTypeTabs;
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/forms/composer_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  late Ledger ledger;
  late List<(ComposeOutcome, Entry)?> outcomes;
  setUp(() {
    ledger = demoLedger();
    outcomes = [];
  });

  /// Opens the composer as 記一筆 does, for [entry] or [refundOf] when
  /// given.
  Future<void> open(
    WidgetTester tester, {
    EntryType type = EntryType.expense,
    Entry? entry,
    Entry? draft,
    Entry? refundOf,
  }) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => outcomes.add(
                await openComposer(
                  context,
                  ledger,
                  editors: composerEditors,
                  type: type,
                  entry: entry,
                  draft: draft,
                  refundOf: refundOf,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Types [digits] on the calculator open, after clearing it.
  Future<void> type(WidgetTester tester, String digits) async {
    for (final key in ['C', ...digits.split(''), Words.done]) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
  }

  Future<void> amount(
    WidgetTester tester,
    String digits, {
    String label = '金額',
  }) async {
    await tester.tap(find.byTooltip(label));
    await tester.pumpAndSettle();
    await type(tester, digits);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
  }

  /// The entries added since [before] entries were in the book.
  List<Entry> added(int before) => ledger.entries.all.skip(before).toList();

  testWidgets('a spending is recorded with the amount, category and account '
      'chosen', (tester) async {
    final count = ledger.entries.length;
    await open(tester);
    await amount(tester, '120');
    await go(tester, ['全部', '購物休閒', '付款帳戶：隨身現金']);
    expect(picked(tester, '付款帳戶：隨身現金'), isTrue);
    await save(tester);
    final made = added(count).single;
    expect(
      (made.type, made.amount, made.category, made.account),
      (EntryType.expense, 120, '購物休閒', 'cash'),
    );
    expect(outcomes.single!.$1, ComposeOutcome.saved);
  });

  testWidgets('the untouched 0 waits in hint; a typed amount is not, '
      'and is read out as spending', (tester) async {
    await open(tester);
    // The amount's own figure, not the keypad's 0.
    Color? colour(String figure) => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(AmountHero),
            matching: find.text(figure),
          ),
        )
        .style
        ?.color;
    // Nothing typed: the placeholder's grey (hint), in light and dark.
    expect(colour('0'), AppColors.hint);
    await amount(tester, '120');
    expect(colour('−120'), isNot(AppColors.hint));
    // Read as 金額, 支出 120 元: the direction in words, not the sign.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == '金額' &&
            w.properties.value == '支出 120 元',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a spending split over categories keeps each part', (
    tester,
  ) async {
    final count = ledger.entries.length;
    await open(tester);
    await amount(tester, '300');
    await go(tester, ['拆分', '居家生活', '交通通勤', '平均分配']);
    expect(find.text('剛好分完'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect(made.amount, 300);
    expect(made.parts.map((p) => p.$2).fold(0, (a, b) => a + b), 300);
    expect(made.parts.map((p) => p.$1), containsAll(['居家生活', '交通通勤']));
  });

  testWidgets('a part of a split is changed on its own, and what is left '
      'over said', (tester) async {
    await open(tester);
    await amount(tester, '300');
    // Split from the category it had, 飲食日常, with one more.
    await go(tester, ['拆分', '居家生活', '平均分配']);
    await go(tester, ['飲食日常\n150']);
    await type(tester, '100');
    expect(find.text('還剩 50'), findsOneWidget);
    await go(tester, ['居家生活\n150']);
    await type(tester, '250');
    expect(find.text('多了 50'), findsOneWidget);
    await save(tester);
    // Not kept while the parts do not add up.
    expect(outcomes, isEmpty);
  });

  testWidgets('a part tapped can be done away with, without typing', (
    tester,
  ) async {
    await open(tester);
    await amount(tester, '300');
    await go(tester, ['拆分', '居家生活', '平均分配']);
    await go(tester, ['居家生活\n150']);
    await go(tester, ['不分到這類']);
    expect(find.text('還剩 150'), findsOneWidget);
    // Not a part any more: grey, with no amount, to be added again.
    await go(tester, ['居家生活']);
    expect(find.text('剛好分完'), findsOneWidget);
  });

  testWidgets('拆分 on the category strip stays whole at its end, however '
      'many categories slide beside it; 新增 is in 全部\'s list, not on the '
      'strip', (tester) async {
    await open(tester);
    expect(
      find.ancestor(
        of: find.text(Words.add),
        matching: find.byType(ChoiceStripItem),
      ),
      findsNothing,
    );
    final add = find.ancestor(
      of: find.text('拆分'),
      matching: find.byType(ChoiceStripItem),
    );
    expect(add, findsOneWidget);
    final box = tester.getRect(add);
    final strip = tester.getRect(
      find.ancestor(of: add, matching: find.byType(ChoiceStrip)),
    );
    // Laid out whole, and inside the strip's own bounds, not slid past.
    expect(box.width, greaterThanOrEqualTo(48));
    expect(box.right, lessThanOrEqualTo(strip.right));
    expect(
      find.ancestor(
        of: add,
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        ),
      ),
      findsNothing,
      reason: 'kept still, not slid out of view',
    );
  });

  testWidgets('a category made from the list is kept and chosen', (
    tester,
  ) async {
    final count = ledger.entries.length;
    await open(tester);
    await amount(tester, '80');
    await go(tester, ['全部', '新增']);
    await tester.enterText(find.byType(TextField).last, '寵物');
    await go(tester, ['儲存']);
    expect(ledger.categories.all.map((c) => c.name), contains('寵物'));
    await save(tester);
    expect(added(count).single.category, '寵物');
  });

  testWidgets('a form put aside comes back the next time, and 重填 clears '
      'it', (tester) async {
    await open(tester);
    await amount(tester, '456');
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    expect(outcomes, [null]);
    expect(ledger.drafts.of('expense'), isNotNull);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('−456'), findsOneWidget);
    await tester.tap(find.byTooltip('全部清掉'));
    await tester.pumpAndSettle();
    expect(find.text('−456'), findsNothing);
    expect(ledger.drafts.of('expense'), isNull);
  });

  testWidgets('a form put aside stays through another entry kept: only the '
      'one it came back in ends it', (tester) async {
    await open(tester);
    await amount(tester, '456');
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    final lunch = ledger.entries.all.firstWhere(
      (e) => e.type == EntryType.expense && e.parts.isEmpty && !e.isRefund,
    );
    await open(tester, entry: lunch);
    await go(tester, ['編輯']);
    await save(tester);
    expect(ledger.drafts.of('expense'), contains('456'));
    await open(tester);
    await save(tester);
    expect(ledger.drafts.of('expense'), isNull);
  });

  testWidgets('a tab keeps its own form put aside', (tester) async {
    await open(tester);
    await go(tester, ['收入']);
    await amount(tester, '900');
    expect(find.bySemanticsLabel(RegExp('有暫存')), findsNothing);
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    expect(find.text('已暫存在「收入」'), findsOneWidget);

    final count = ledger.entries.length;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('+900'), findsNothing);
    // The tab it is under is marked.
    expect(find.bySemanticsLabel('收入，有暫存'), findsOneWidget);
    await go(tester, ['收入']);
    expect(find.text('+900'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect((made.type, made.amount), (EntryType.income, 900));
    // Recorded, the form put aside is gone.
    expect(ledger.drafts.of('income'), isNull);
  });

  /// The tab chosen along the top.
  String tab(WidgetTester tester) {
    final tabs = tester.widget<EntryTypeTabs>(find.byType(EntryTypeTabs));
    return tabs.labels[tabs.selected];
  }

  /// Swipes across the form to the tab [by] on: 1 for the next one.
  Future<void> swipe(WidgetTester tester, int by, {Finder? from}) async {
    await tester.fling(
      from ?? find.byType(AmountHero),
      Offset(-200.0 * by, 0),
      1000,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a swipe across the form moves to the tab beside it, and '
      'nowhere past the last', (tester) async {
    await open(tester);
    await swipe(tester, -1);
    expect(tab(tester), '支出');
    for (final next in ['收入', '轉帳', '投資', '投資']) {
      await swipe(tester, 1);
      expect(tab(tester), next);
    }
    await swipe(tester, -1);
    expect(tab(tester), '轉帳');
    // Nothing was written: nothing to ask about.
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(find.text('要捨棄修改嗎？'), findsNothing);
    expect(outcomes, [null]);
  });

  testWidgets('what was typed is there again on the way back, and is asked '
      'about from another tab', (tester) async {
    final count = ledger.entries.length;
    await open(tester);
    await amount(tester, '250');
    await go(tester, ['全部', '購物休閒']);
    await swipe(tester, 1);
    expect(tester.widget<AmountHero>(find.byType(AmountHero)).empty, isTrue);
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(find.text('要捨棄修改嗎？'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    await swipe(tester, -1);
    await save(tester);
    final made = added(count).single;
    expect((made.amount, made.category), (250, '購物休閒'));
  });

  testWidgets('put aside from another tab, what was typed on the one left '
      'is kept too', (tester) async {
    await open(tester);
    await amount(tester, '250');
    await swipe(tester, 1);
    await amount(tester, '900');
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('−250'), findsOneWidget);
    await swipe(tester, 1);
    expect(find.text('+900'), findsOneWidget);
  });

  testWidgets('a row of choices slid sideways stays on its tab, and an entry '
      'opened has no tab to swipe to', (tester) async {
    await open(tester, type: EntryType.buy);
    final row = find
        .byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        )
        .first;
    await swipe(tester, 1, from: row);
    await swipe(tester, -1, from: row);
    expect(tab(tester), '投資');

    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    final lunch = ledger.entries.all.lastWhere(
      (e) => e.type == EntryType.expense && !e.isRefund,
    );
    await open(tester, entry: lunch);
    await go(tester, ['編輯']);
    final before = tester.widget<AmountHero>(find.byType(AmountHero)).value;
    await swipe(tester, 1);
    expect(tester.widget<AmountHero>(find.byType(AmountHero)).value, before);
    expect(find.text('編輯中'), findsOneWidget);
  });

  testWidgets('a form half written is kept as the app leaves, and let go '
      'when it is left', (tester) async {
    await open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    // Nothing written: nothing kept.
    expect(ledger.drafts.of('expense'), isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await amount(tester, '77');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(ledger.drafts.of('expense'), contains('77'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    // The book may lock yet: kept until the form is done with.
    expect(ledger.drafts.of('expense'), contains('77'));
    await save(tester);
    expect(ledger.drafts.of('expense'), isNull);
  });

  testWidgets('an entry looked at is changed with 編輯', (tester) async {
    final lunch = ledger.entries.all.firstWhere(
      (e) => e.type == EntryType.expense && e.parts.isEmpty && !e.isRefund,
    );
    await open(tester, entry: lunch);
    expect(find.text(Words.edit), findsOneWidget);
    await save(tester);
    expect(find.text('編輯中'), findsOneWidget);
    await amount(tester, '999');
    expect(find.bySemanticsLabel('儲存修改'), findsOneWidget);
    await save(tester);
    expect(ledger.entries.byId(lunch.id)!.amount, 999);
    expect(outcomes.single!.$1, ComposeOutcome.saved);
  });

  testWidgets('an entry looked at is deleted without asking: its note '
      'offers 復原', (tester) async {
    final lunch = ledger.entries.all.firstWhere(
      (e) => e.type == EntryType.expense,
    );
    await open(tester, entry: lunch);
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(outcomes.single!.$1, ComposeOutcome.deleted);
    expect(outcomes.single!.$2.id, lunch.id);
  });

  testWidgets('a spending looked at offers its refund', (tester) async {
    final lunch = ledger.entries.all.firstWhere(
      (e) =>
          e.type == EntryType.expense &&
          ledger.entryQueryService.refundable(e) > 0,
    );
    await open(tester, entry: lunch);
    await go(tester, ['退款']);
    expect(outcomes.single!.$1, ComposeOutcome.refund);
  });

  testWidgets('a refund is recorded against the spending it gives back', (
    tester,
  ) async {
    final bought = ledger.entries.all.firstWhere(
      (e) =>
          e.type == EntryType.expense &&
          ledger.entryQueryService.refundable(e) > 50,
    );
    final count = ledger.entries.length;
    await open(tester, refundOf: bought);
    expect(find.text('退款'), findsOneWidget);
    await amount(tester, '50', label: '退款金額');
    expect(find.bySemanticsLabel('記下退款'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect(
      (made.type, made.amount, made.refundOf),
      (EntryType.income, 50, bought.id),
    );
  });

  testWidgets('a draft given, such as a card payment, opens filled in', (
    tester,
  ) async {
    final count = ledger.entries.length;
    await open(
      tester,
      draft: Entry(
        id: '',
        date: ledger.today,
        type: EntryType.transfer,
        amount: 1500,
        account: 'bank',
        to: 'cash',
      ),
    );
    expect(find.bySemanticsLabel('記下轉帳'), findsOneWidget);
    await save(tester);
    final made = added(count).single;
    expect(
      (made.type, made.amount, made.account, made.to),
      (EntryType.transfer, 1500, 'bank', 'cash'),
    );
  });

  testWidgets('a spending paid partly for a friend is two entries, the '
      'friend\'s share owed', (tester) async {
    final count = ledger.entries.length;
    final owed = ledger.balanceService.balance('lent');
    await open(tester);
    await go(tester, ['代墊', '代墊朋友', '${Words.done}（1 人）']);
    await amount(tester, '500');
    // Shared evenly, one's own half counted as spending.
    expect(find.bySemanticsLabel('記下支出'), findsOneWidget);
    await save(tester);
    final made = added(count);
    expect(made, hasLength(2));
    expect(
      made.map((e) => e.type),
      containsAll([EntryType.expense, EntryType.transfer]),
    );
    expect(ledger.balanceService.balance('lent'), owed + 250);
  });

  testWidgets('money paid back by a friend is recorded against what they owe', (
    tester,
  ) async {
    final owed = ledger.balanceService.balance('lent');
    await open(tester);
    await go(tester, ['收入', '對方還錢']);
    expect(find.bySemanticsLabel('記下還款'), findsOneWidget);
    await save(tester);
    // It opens at all they owe.
    expect(ledger.balanceService.balance('lent'), 0);
    expect(owed, greaterThan(0));
  });

  testWidgets('取消 leaves an untouched form at once; one written in '
      'asks 要捨棄修改嗎？ first, and 繼續編輯 keeps it', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(find.text('要捨棄修改嗎？'), findsNothing);
    expect(outcomes, [null]);

    final count = ledger.entries.length;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await amount(tester, '120');
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(find.text('要捨棄修改嗎？'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    // Still there, as written: saved as usual.
    await save(tester);
    expect(added(count).single.amount, 120);
    expect(outcomes.last!.$1, ComposeOutcome.saved);
  });

  testWidgets('back on a form written in asks, and 捨棄 drops it', (
    tester,
  ) async {
    final count = ledger.entries.length;
    await open(tester);
    await amount(tester, '75');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('要捨棄修改嗎？'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(find.byType(Composer), findsNothing);
    expect(ledger.entries.length, count);
    expect(outcomes, [null]);
  });

  testWidgets('a new category the book refuses is not taken', (tester) async {
    final names = ['#家用', '其他二'];
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Composer(
            ledger: ledger,
            type: EntryType.expense,
            categoryEditor: (
              context, {
              required title,
              required initial,
              required colors,
              ledger,
            }) async => initial.copyWith(name: names.removeAt(0)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state<ComposerState>(find.byType(Composer));
    expect(await state.newCategory(), isNull);
    expect(ledger.categories.all.any((c) => c.name == '#家用'), isFalse);
    // Said in the form, not only in a note the sheet would cover.
    expect(state.shownProblem, describeProblem(const NameTaken()));
    expect(await state.newCategory(), '其他二');
  });

  testWidgets('a refund opened again shows the refund form, no '
      'category of its own', (tester) async {
    final bought = ledger.entries.all.firstWhere(
      (e) =>
          e.type == EntryType.expense &&
          e.parts.isEmpty &&
          ledger.entryQueryService.refundable(e) > 50,
    );
    final refund = Entry(
      id: 'back',
      date: bought.date,
      type: EntryType.income,
      amount: 50,
      account: bought.account,
      category: bought.category,
      tags: bought.tags,
      refundOf: bought.id,
    );
    ledger.entryCommands.add(refund);
    await open(tester, entry: refund);
    await save(tester);
    expect(find.text('編輯中'), findsOneWidget);
    // As a new refund is written: 退款金額 and how much is left to give
    // back, no category strip.
    expect(find.bySemanticsLabel(RegExp('^退款金額')), findsWidgets);
    expect(find.textContaining('最多可退'), findsOneWidget);
    expect(find.text(bought.category), findsNothing);
    await amount(tester, '40', label: '退款金額');
    await save(tester);
    final kept = ledger.entries.byId('back')!;
    expect(
      (kept.amount, kept.category, kept.refundOf),
      (40, bought.category, bought.id),
    );
  });
}
