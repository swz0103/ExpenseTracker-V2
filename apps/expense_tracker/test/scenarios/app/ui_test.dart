import 'dart:io';

import 'package:design/keys.dart';
import 'package:design/charts/treemap.dart';
import 'package:expense_tracker/src/core/widgets/calculator.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_page.dart';
import 'package:ledger_reports/testing.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:expense_tracker/src/core/widgets/swipe_actions.dart';
import 'package:expense_tracker/src/core/messages/record_menu_messages.dart';
import 'package:expense_tracker/src/core/widgets/pickers_days.dart';
import 'package:design/page_header.dart';
import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';

/// [title] as the header of the page open.
Finder titled(String title) =>
    find.descendant(of: find.byType(PageHeader), matching: find.text(title));

void main() {
  // Lay pages out with the app's own font, so widths match a phone.
  setUpAll(() async {
    for (final (family, files) in const [
      ('Nunito', ['Nunito-Medium', 'Nunito-Bold', 'Nunito-ExtraBold']),
      ('NotoSansTC', ['NotoSansTC-Medium', 'NotoSansTC-ExtraBold']),
    ]) {
      final loader = FontLoader(family);
      for (final file in files) {
        final bytes = File('fonts/$file.ttf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    }
  });

  group('the demo book matches the approved preview', () {
    final ledger = demoLedger();

    test('month figures', () {
      expect(ledger.reportService.income(2026, 10), 52000);
      expect(ledger.reportService.expense(2026, 10), 17519);
      expect(ledger.reportService.expense(2026, 9), 27074);
      expect(ledger.reportService.spentOn(DateTime.utc(2026, 10, 4)), 1390);
      expect(
        ledger.entries.onDay(DateTime.utc(2026, 10, 4)).first.note,
        '週末點心',
      );
    });

    test('balances and investments', () {
      expect(ledger.balanceService.balance('cash'), 11990);
      expect(ledger.balanceService.balance('bank'), 177641);
      expect(ledger.balanceService.balance('card'), -10829);
      final worth = ledger.balanceService.netWorth(ledger.today);
      expect(worth.owedBy['card'], 10829);
      expect(ledger.holdings.marketValue, 786528);
      expect(ledger.holdings.marketValue - ledger.holdings.costBasis, 82598);
      expect(ledger.holdings.dayChange, 2717);
      expect(worth.held, 1276359);
      expect(ledger.holdings.dividends, 50970);
    });

    test('budgets and recurring items', () {
      expect(ledger.budgets.forCategory(allSpending).limit, 32000);
      expect(
        [for (final r in ledger.recurringService.upcoming) r.name],
        ['Netflix', '家用網路', '瑜珈月費'],
      );
      expect(ledger.recurringService.due, isEmpty);
    });

    test('four weeks of an account end on its balance', () {
      final weeks = ledger.balanceService.weeklyChanges('cash');
      expect(weeks, hasLength(4));
      expect(weeks.last.$1, DateTime.utc(2026, 10, 4));
      expect(weeks.last.$2, -1390);
    });
  });

  test('trades are replayed, and an oversold trade is refused', () {
    final ledger = demoLedger();
    ledger.entryCommands.add(
      Entry(
        id: 'buy',
        date: ledger.today,
        type: EntryType.buy,
        amount: 5820,
        account: 'bank',
        holding: '0050',
        shares: 100,
      ),
    );
    expect(ledger.holding('0050')!.shares, 3100);
    expect(ledger.balanceService.balance('bank'), 177641 - 5820);
    expect(
      () => ledger.entryCommands.add(
        Entry(
          id: 'sell',
          date: ledger.today,
          type: EntryType.sell,
          amount: 1000,
          account: 'bank',
          holding: '2603',
          shares: 50,
        ),
      ),
      throwsA(isA<RecordRefused>()),
    );
    expect(ledger.holding('2603')!.shares, 3);
    final removed = ledger.entryCommands.remove('buy')!;
    expect(ledger.holding('0050')!.shares, 3000);
    ledger.entryCommands.restore(removed);
    expect(ledger.holding('0050')!.shares, 3100);
  });

  test('splits, refunds and transfer fees count as spending', () {
    final ledger = demoLedger();
    final day = ledger.today;
    final before = ledger.reportService.expense(2026, 10);
    ledger.entryCommands.add(
      Entry(
        id: 'split',
        date: day,
        type: EntryType.expense,
        amount: 1000,
        account: 'cash',
        category: '飲食日常',
        parts: const [('飲食日常', 600), ('居家生活', 400)],
      ),
    );
    expect(ledger.reportService.expense(2026, 10), before + 1000);
    expect(ledger.reportService.spendingBetween(day, day)['居家生活'], 400);
    final split = ledger.entries.byId('split')!;
    ledger.entryCommands.add(
      Entry(
        id: 'refund',
        date: day,
        type: EntryType.income,
        amount: 300,
        account: 'cash',
        category: '飲食日常',
        refundOf: split.id,
      ),
    );
    expect(ledger.reportService.expense(2026, 10), before + 700);
    expect(ledger.reportService.income(2026, 10), 52000);
    expect(ledger.entryQueryService.refundable(split), 700);
    final bank = ledger.balanceService.balance('bank');
    ledger.entryCommands.add(
      Entry(
        id: 'move',
        date: day,
        type: EntryType.transfer,
        amount: 10000,
        account: 'bank',
        category: '轉帳',
        to: 'digital',
        fee: 15,
      ),
    );
    expect(ledger.balanceService.balance('bank'), bank - 10015);
    expect(ledger.reportService.expense(2026, 10), before + 715);
  });

  test('sales take the oldest lots first, and cards bill by instalment', () {
    final ledger = demoLedger();
    ledger.entryCommands.add(
      Entry(
        id: 'buy',
        date: ledger.today,
        type: EntryType.buy,
        amount: 6000,
        account: 'bank',
        holding: '2603',
        shares: 30,
        fee: 20,
      ),
    );
    expect(ledger.holdings.lotsOf('2603'), hasLength(2));
    expect(ledger.holdings.saleCost('2603', 3), 510);
    expect(ledger.holdings.saleCost('2603', 33), 510 + 6020);
    final card = ledger.account('card');
    final phone = ledger.statementService.instalmentsOn(card).single;
    expect(phone.note, 'iPhone 17');
    expect(ledger.statementService.billedPeriods(phone, ledger.today), 3);
    expect(card.billed(phone, ledger.today), 9000);
  });

  test('confirming a recurring item books it once', () {
    final ledger = demoLedger();
    final netflix = ledger.recurringService.upcoming.first;
    ledger.recurringCommands.confirm(netflix);
    final booked = [
      for (final e in ledger.entries.inMonth(2026, 10))
        if (e.recurring == netflix.id) e.amount,
    ];
    expect(booked, [390]);
    expect(
      [for (final r in ledger.recurringService.upcoming) r.id],
      ['internet', 'yoga'],
    );
  });

  test('the calculator and the treemap', () {
    expect(evaluate('12+3×4−5÷2'), 21.5);
    expect(evaluate('7×'), isNull);
    expect(evaluate(''), 0);
    const box = Rect.fromLTWH(0, 0, 100, 100);
    final rects = treemapLayout([600, 300, 100], box);
    expect(rects[0].width * rects[0].height, closeTo(6000, 0.01));
    expect(rects[2].width * rects[2].height, closeTo(1000, 0.01));
  });

  test('report periods step by their own length and compare by months', () {
    final today = DateTime.utc(2026, 10, 4);
    final quarter = ReportPeriod.of(ReportSpan.quarter, today);
    expect(quarter.title, '2026 年 第 4 季');
    expect(quarter.to, DateTime.utc(2026, 12, 31));
    expect(quarter.step(-1).title, '2026 年 第 3 季');
    expect(quarter.step(-1).step(1), quarter);
    final month = ReportPeriod.of(ReportSpan.month, today);
    expect(month.stretches, hasLength(5));
    expect(month.stretches.last.$3, DateTime.utc(2026, 10, 31));
    final range = ReportPeriod.range(
      DateTime.utc(2026, 3, 9),
      DateTime.utc(2026, 5, 2),
    );
    expect(range.months, 3);
    expect(range.step(1).title, '2026/6 – 2026/8');
  });

  Future<Ledger> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ledger = demoLedger();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: AppShell(ledger: ledger),
      ),
    );
    await tester.pumpAndSettle();
    return ledger;
  }

  testWidgets('UX-08: a tab, and 設定 on 更多, open a page of their own '
      'name', (tester) async {
    await show(tester);
    for (final tab in ['紀錄', '帳戶']) {
      await tester.tap(find.byKey(Keys.tab(tab)));
      await tester.pumpAndSettle();
      expect(titled(tab), findsOneWidget, reason: tab);
    }
    await tester.tap(find.byKey(Keys.tab('更多')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.tool('設定')));
    await tester.pumpAndSettle();
    expect(find.text('設定與資料'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.header == true,
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.header == true,
        ),
        matching: find.text('設定'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('every place opens', (tester) async {
    await show(tester);
    expect(find.text('首頁'), findsWidgets);
    expect(find.text('17,519'), findsOneWidget);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    expect(titled('紀錄'), findsOneWidget);
    await tester.tap(find.byKey(Keys.tab('帳戶')));
    await tester.pumpAndSettle();
    expect(titled('帳戶'), findsOneWidget);
    // A card behind slides to the front first; a tap on it then opens it.
    await tester.tap(find.text('日常銀行'));
    await tester.pumpAndSettle();
    expect(find.text('近四週'), findsNothing);
    await tester.tap(find.text('日常銀行'));
    await tester.pumpAndSettle();
    expect(find.text('近四週'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.tab('更多')));
    await tester.pumpAndSettle();
    for (final (tool, mark) in const [
      ('財務報表', '收支與淨資產'),
      ('投資與股息', '市值'),
      ('代墊與借貸', '別人欠你'),
      ('預算管理', '分類與標籤額度'),
      ('定期交易', '還沒扣'),
      ('分類', '新增'),
      ('設定', '匯入與匯出'),
    ]) {
      await tester.tap(find.byKey(Keys.tool(tool)));
      await tester.pumpAndSettle();
      expect(find.text(mark), findsOneWidget, reason: tool);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
    }
    // A page of settings returns to the list of them.
    await tester.tap(find.byKey(Keys.tool('設定')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.tool('匯入與匯出')));
    await tester.pumpAndSettle();
    expect(find.text('匯出 CSV'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('最近刪除'), findsOneWidget);
  });

  testWidgets('an expense is recorded with the calculator', (tester) async {
    final ledger = await show(tester);
    await tester.tap(find.byTooltip('記一筆'));
    await tester.pumpAndSettle();
    // No title: the tabs say what is written.
    expect(find.text('新增支出'), findsNothing);
    await tester.tap(find.byKey(Keys.save));
    await tester.pump();
    expect(find.text('請輸入金額'), findsOneWidget);
    // The calculator mark beside the amount.
    await tester.tap(find.byTooltip('金額'));
    await tester.pumpAndSettle();
    for (final key in ['1', '8', '0', '完成']) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
    expect(
      find.descendant(of: find.byType(Composer), matching: find.text('−180')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    expect(find.text('已記下'), findsOneWidget);
    expect(ledger.reportService.expense(2026, 10), 17519 + 180);
  });

  testWidgets('lending sits under expense and repayment under income', (
    tester,
  ) async {
    final ledger = await show(tester);
    Finder inSheet(String text) =>
        find.descendant(of: find.byType(Composer), matching: find.text(text));
    Future<void> type(String label, List<String> keys) async {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
      for (final key in [...keys, '完成']) {
        await tester.tap(find.byKey(Keys.calc(key)));
        await tester.pumpAndSettle();
      }
    }

    await tester.tap(find.byTooltip('記一筆'));
    await tester.pumpAndSettle();
    expect(inSheet('代墊'), findsOneWidget);
    await tester.tap(inSheet('代墊'));
    await tester.pumpAndSettle();
    // Whom it is paid for, inside the sheet.
    expect(inSheet('代墊給誰'), findsOneWidget);
    await tester.tap(inSheet('代墊朋友'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('${Words.done}（1 人）'));
    await tester.pumpAndSettle();
    // Shared evenly, one's own share counted; all of it for the friend.
    await type('金額', ['5', '0', '0']);
    expect(inSheet('250'), findsNWidgets(2));
    await tester.tap(inSheet('代墊朋友'));
    await tester.pumpAndSettle();
    for (final key in ['C', '5', '0', '0', '完成']) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    expect(ledger.balanceService.balance('lent'), 3200 + 500);
    expect(ledger.reportService.expense(2026, 10), 17519);

    await tester.tap(find.byTooltip('記一筆'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('收入'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('對方還錢'));
    await tester.pumpAndSettle();
    expect(inSheet('代墊朋友 還錢'), findsOneWidget);
    // It opens at all they owe; cleared, 300 of it.
    await type('還款金額', ['C', '3', '0', '0']);
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    expect(ledger.balanceService.balance('lent'), 3700 - 300);
    expect(ledger.reportService.income(2026, 10), 52000);
  });

  testWidgets('a deleted entry can be restored: not asked first (D82)', (
    tester,
  ) async {
    final ledger = await show(tester);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('週末點心'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.discard));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(ledger.reportService.expense(2026, 10), 17519 - 200);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.reportService.expense(2026, 10), 17519);
  });

  testWidgets('a row slid open offers edit and delete', (tester) async {
    final ledger = await show(tester);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    expect(find.text('編輯'), findsNothing);
    await tester.drag(find.text('週末點心'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.text('編輯'), findsOneWidget);
    // A tap on the row closes it rather than opening the entry.
    final row = find.ancestor(
      of: find.text('週末點心'),
      matching: find.byType(SwipeActions),
    );
    await tester.tapAt(tester.getTopLeft(row) + const Offset(40, 12));
    await tester.pumpAndSettle();
    expect(find.text('編輯'), findsNothing);
    expect(find.byType(Composer), findsNothing);
    await tester.drag(find.text('週末點心'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    // So does a tap anywhere else.
    await tester.tap(find.byType(PageHeader));
    await tester.pumpAndSettle();
    expect(find.text('編輯'), findsNothing);
    await tester.drag(find.text('週末點心'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.swipe('刪除')).first);
    await tester.pumpAndSettle();
    expect(ledger.reportService.expense(2026, 10), 17519 - 200);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.reportService.expense(2026, 10), 17519);
  });

  testWidgets('a row slid all the way is deleted at once, and comes back '
      'with 復原 (H1)', (tester) async {
    final ledger = await show(tester);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('週末點心')),
    );
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(-40, 0));
      await tester.pump();
    }
    expect(find.text(Words.releaseToDelete), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    // No question first.
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(ledger.reportService.expense(2026, 10), 17519 - 200);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.reportService.expense(2026, 10), 17519);
  });

  testWidgets('a long press opens the quick menu; 刪除 there deletes at '
      'once (H2)', (tester) async {
    final ledger = await show(tester);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('週末點心'));
    await tester.pumpAndSettle();
    for (final label in [
      RecordMenuWords.changeCategory,
      RecordMenuWords.changeAccount,
      RecordMenuWords.changeDate,
      RecordMenuWords.makeLend,
      RecordMenuWords.pickMany,
      Words.delete,
    ]) {
      expect(find.byKey(Keys.menu(label)), findsOneWidget, reason: label);
    }
    await tester.tap(find.byKey(Keys.menu(Words.delete)));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(ledger.reportService.expense(2026, 10), 17519 - 200);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.reportService.expense(2026, 10), 17519);
  });

  testWidgets('改日期 and 變成代墊 open the record to change, on its day or '
      'on whom it was paid for (H2)', (tester) async {
    await show(tester);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('週末點心'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.menu(RecordMenuWords.changeDate)));
    await tester.pumpAndSettle();
    expect(find.byType(Composer), findsOneWidget);
    expect(find.byType(DayChoices), findsOneWidget);
    // The calendar floats over the form: a tap off it, then the form.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(DayChoices), findsNothing);
    Navigator.of(tester.element(find.byType(Composer))).pop();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('週末點心'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.menu(RecordMenuWords.makeLend)));
    await tester.pumpAndSettle();
    expect(find.text('代墊給誰'), findsOneWidget);
  });

  testWidgets('picked entries are deleted at once and come back', (
    tester,
  ) async {
    final ledger = await show(tester);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('週末點心'));
    await tester.pumpAndSettle();
    // A long press opens the menu; 多選 picks the record (H2).
    await tester.tap(find.byKey(Keys.menu(RecordMenuWords.pickMany)));
    await tester.pumpAndSettle();
    expect(find.textContaining('已選 1 筆'), findsOneWidget);
    await tester.tap(find.byKey(Keys.deletePicked));
    await tester.pumpAndSettle();
    expect(ledger.reportService.expense(2026, 10), 17519 - 200);
    expect(ledger.trash.all.single.entry.note, '週末點心');
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.reportService.expense(2026, 10), 17519);
    expect(ledger.trash.all, isEmpty);
  });

  testWidgets('hidden amounts show as dots and come back', (tester) async {
    await show(tester);
    expect(find.text('17,519'), findsOneWidget);
    await tester.tap(find.byTooltip('隱藏金額'));
    await tester.pumpAndSettle();
    expect(find.text('17,519'), findsNothing);
    expect(find.text('••••'), findsWidgets);
    await tester.tap(find.byTooltip('顯示金額'));
    await tester.pumpAndSettle();
    expect(find.text('17,519'), findsOneWidget);
  });

  testWidgets('the colours change in place, keeping the page open', (
    tester,
  ) async {
    addTearDown(() => Shade.dark = false);
    await show(tester);
    await tester.tap(find.byKey(Keys.tab('紀錄')));
    await tester.pumpAndSettle();
    final page = tester.state(find.byType(EntriesPage));
    Shade.show(dark: true);
    await tester.pumpAndSettle();
    expect(AppColors.paper.computeLuminance(), lessThan(0.05));
    expect(tester.state(find.byType(EntriesPage)), same(page));
    Shade.show(dark: false);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(EntriesPage)), same(page));
  });
}
