import 'package:core/percent/percent.dart';
import 'package:design/design_system.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/amount_messages.dart';
import 'package:expense_tracker/src/core/widgets/shown_amounts.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/plan_section.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import '../../../../support/large_book.dart';

import '../../../../support/places.dart';

/// 總覽's budget card (本月超支 with the amount over), and
/// how it stands beside 下一筆扣款 (首頁, 2026-12-20).
void main() {
  setUpAll(loadFonts);

  testWidgets('a whole budget spent past reads 本月超支 and how much over', (
    tester,
  ) async {
    final ledger = demoLedger();
    // 2026-10-04: what October has spent so far, against a budget of 1.
    final spent = ledger.reportService.expense(2026, 10);
    expect(spent, greaterThan(1));
    ledger.budgetCommands.setBudget(allSpending, 1);
    await show(tester, 360, 1, book: ledger);
    expect(find.text('本月超支'), findsOneWidget);
    expect(find.text('還能花'), findsNothing);
  });

  testWidgets('a whole budget not reached reads 還能花, with the share '
      'used said as used', (tester) async {
    final ledger = demoLedger();
    final spent = ledger.reportService.expense(2026, 10);
    ledger.budgetCommands.setBudget(allSpending, spent * 2);
    await show(tester, 360, 1, book: ledger);
    expect(find.text('還能花'), findsOneWidget);
    expect(find.text('本月超支'), findsNothing);
    expect(find.text('已用 50%'), findsOneWidget);
  });

  testWidgets('a budget spent far past says so in words, not in seven '
      'figures of a percent', (tester) async {
    final ledger = demoLedger();
    ledger.budgetCommands.setBudget(allSpending, 1);
    await show(tester, 360, 1, book: ledger);
    expect(find.text('已用 超過 999%'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d{4,}%')), findsNothing);
  });

  // Asked at every text size, as every row of figure cards is.
  // 下一筆扣款 shows one item's amount since 首頁 (2026-12-20),
  // not the sum due, so a large book's figures stay side by side on a
  // small phone too, neither shrunk by more than a tenth.
  for (final (name, book) in [
    ('a large book', largeLedger),
    ('the demo', demoLedger),
  ]) {
    testWidgets('at 100% on 320 dp, $name: 預算 and 下一筆扣款 side by side', (
      tester,
    ) async {
      await show(tester, 320, 1, book: book());
      final budget = tester.getCenter(find.text('還能花'));
      final due = tester.getCenter(find.text('下一筆扣款'));
      expect((budget.dy - due.dy).abs() < 1, isTrue);
      expect(due.dx > budget.dx, isTrue);
    });
  }

  // 總覽's budget card reads the whole budget as the service gives it
  // (wholeBudget): what is spent, what it allows and the share used, the
  // numbers 更多, the home widget and 預算管理 read.
  for (final quarters in [1, 3, 5]) {
    testWidgets('spent at $quarters quarters of the whole budget: the card '
        "shows the service's share and what is left or over", (tester) async {
      final ledger = demoLedger();
      final today = ledger.today;
      final spent = ledger.reportService.expense(today.year, today.month);
      expect(spent, greaterThan(0));
      ledger.budgetCommands.setBudget(allSpending, spent * 4 ~/ quarters);
      final whole = ledger.budgetSpending.budgetService.wholeBudget(
        today.year,
        today.month,
      )!;
      await show(tester, 360, 1, book: ledger);
      expect(
        find.text(usedShare(percent(whole.spent, whole.allowed))),
        findsOneWidget,
      );
      final left = whole.allowed - whole.spent;
      expect(find.text(quarters > 4 ? '本月超支' : '還能花'), findsOneWidget);
      expect(find.text(ledger.money(left.abs())), findsWidgets);
    });
  }

  // The user, 2026-12-22: three to a row, and the row read across. Each
  // row of the cards on one line whatever the fonts and however far a
  // word is shrunk, and no title pushed off by a badge.
  Ledger spentTo(int share) {
    final ledger = demoLedger();
    final spent = ledger.reportService.expense(2026, 10);
    ledger.budgetCommands.setBudget(allSpending, spent * 100 ~/ share);
    return ledger;
  }

  final states = <String, (Ledger Function(), String, String)>{
    'a budget within': (() => spentTo(55), '還能花', '已用 55%'),
    'a budget near its limit': (() => spentTo(92), '還能花', '快用完 · 92%'),
    'a budget over': (() => spentTo(130), '本月超支', '已用 130%'),
    'a budget far over': (
      () => demoLedger()..budgetCommands.setBudget(allSpending, 1),
      '本月超支',
      '已用 超過 999%',
    ),
    'a large book': (largeLedger, '還能花', '已用 73%'),
  };
  for (final MapEntry(key: name, value: (book, title, share))
      in states.entries) {
    for (final width in [320.0, 360.0, 411.0]) {
      testWidgets('$name on ${width.toInt()} dp: three cards, each row of '
          'them on one line', (tester) async {
        await show(tester, width, 1, book: book());
        final plan = find.byType(PlanSection);
        Finder text(Pattern words) =>
            find.descendant(of: plan, matching: find.textContaining(words));
        double middle(Pattern words) => tester.getCenter(text(words)).dy;
        final figures = [
          for (final figure in tester.widgetList<Text>(
            text(RegExp(r'^(▲\u00A0)?[\d,]+$')),
          ))
            tester.getCenter(find.byWidget(figure)).dy,
        ];
        expect(figures, hasLength(3));
        for (final row in [
          [middle(title), middle('下一筆扣款'), middle('投資今日')],
          figures,
          [
            tester.getCenter(find.descendant(of: plan, matching: _bar)).dy,
            middle('Netflix'),
            middle(RegExp(r'^\d+\.\d%$')),
          ],
          [middle(share), middle('明天'), middle('10/2 收盤')],
        ]) {
          for (final at in row) {
            expect(at, closeTo(row.first, 0.6), reason: '$row');
          }
        }
        // As tall as its rows: no blank left under them.
        final under = tester.getRect(text('明天')).bottom;
        expect(tester.getRect(plan).bottom - under, lessThan(20));
      });
    }
  }

  testWidgets('a book that holds nothing keeps the three: 投資今日 says so '
      '(2026-12-25)', (tester) async {
    await show(tester, 360, 1, height: 800, book: newLedger());
    final plan = find.byType(PlanSection);
    final cards = find.descendant(of: plan, matching: find.byType(ColorCard));
    expect(cards, findsNWidgets(3));
    expect({
      for (final i in [0, 1, 2]) tester.getTopLeft(cards.at(i)).dy,
    }, hasLength(1));
    expect(find.text('尚無持股'), findsOneWidget);
    expect(find.text('尚無收盤價'), findsNothing);
  });

  testWidgets('投資今日 says how many stocks are not in it yet, in place of '
      'the day, and in full to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, 360, 1, height: 800, book: _oneLate());
    final plan = find.byType(PlanSection);
    Finder text(String words) =>
        find.descendant(of: plan, matching: find.text(words));
    // 8,000 of the 1,008,000 that 2330 alone was worth.
    expect(text('0.8%'), findsOneWidget);
    expect(text('1 檔尚未更新'), findsOneWidget);
    expect(text('10/2 收盤'), findsNothing);
    expect(
      find.semantics.byPredicate(
        (n) => n.label == '投資今日，跌 8,000 元，當日跌 0.8%，10/2 收盤，1 檔尚未更新',
      ),
      findsOne,
    );
    semantics.dispose();
  });

  for (final (share, filled) in [(1, 1), (55, 6), (99, 9), (100, 10)]) {
    testWidgets('$share% of the budget used fills $filled of ten segments', (
      tester,
    ) async {
      final ledger = demoLedger();
      final spent = ledger.reportService.expense(2026, 10);
      ledger.budgetCommands.setBudget(allSpending, spent * 100 ~/ share);
      await show(tester, 360, 1, book: ledger);
      expect(tester.widget<DayBar>(_bar).passed, filled);
    });
  }
}

/// 1,000 shares of 2330 down 8 to 1,000, and 1,000 of 0050 whose close is
/// of the day before.
Ledger _oneLate() => Ledger(
  today: DateTime.utc(2026, 10, 4),
  accounts: const [],
  categories: [],
  entries: const [],
  holdings: const [
    Holding('2330', '台積電', shares: 1000, price: 1000, cost: 900000, change: 0),
    Holding('0050', '元大台灣50', shares: 1000, price: 100, cost: 90000, change: 0),
  ],
  budgets: const [],
  recurring: const [],
  moves: const {'2330': -8, '0050': 2},
  quotedOn: DateTime.utc(2026, 10, 2),
  quoteDays: {
    '2330': DateTime.utc(2026, 10, 2),
    '0050': DateTime.utc(2026, 10, 1),
  },
);

final _bar = find.byType(DayBar);
