import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/motion.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/feature/budgets_month_picker.dart';
import 'package:ledger_budgets/src/feature/budgets_pace.dart' show BudgetLimit;
import 'package:ledger_budgets/src/feature/budgets_page.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';
import '../support/period.dart';

FakeBook _book({
  List<Budget>? budgets,
  DateTime? today,
  Set<String> outside = const {},
}) => FakeBook(
  outside: outside,
  today: today ?? DateTime.utc(2026, 10, 10),
  entries: [
    spend('a', 900),
    spend('b', 300, category: '交通', tags: ['旅行']),
    spend('c', 2000, month: 9),
    spend('d', 100, month: 8),
  ],
  budgets:
      budgets ??
      [
        const Budget(allSpending, 3000, carry: true),
        const Budget('飲食', 1000),
        const Budget('#旅行', 200),
      ],
);

Future<FakeNav> _show(WidgetTester tester, FakeBook book) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final nav = FakeNav();
  await tester.pumpWidget(
    onScreen(BudgetsPage(book: pageBook(book), nav: nav)),
  );
  return nav;
}

void main() {
  testWidgets('what the whole budget leaves out is said by what is used, '
      'and its own limit still counts it', (tester) async {
    await _show(tester, _book(outside: {'飲食'}));
    // September was all 飲食: its whole limit came over.
    expect(
      find.text('已用 300 / 6,000（含上月剩 3,000） · 不含飲食', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('飲食'), findsOneWidget);
  });

  testWidgets('this month: the whole budget, its pace, and each limit the '
      'most used first', (tester) async {
    final nav = await _show(tester, _book());
    expect(find.text('預算管理'), findsOneWidget);
    expect(shownPeriod('2026 年 10 月'), findsOneWidget);
    expect(find.text('飲食'), findsOneWidget);
    expect(find.text('#旅行'), findsOneWidget);
    await turnPeriod(tester, -1);
    expect(shownPeriod('2026 年 9 月'), findsOneWidget);
    expect(find.text('回本月'), findsOneWidget);
    await turnPeriod(tester, 1);
    expect(shownPeriod('2026 年 10 月'), findsOneWidget);
    await turnPeriod(tester, -1);
    await tester.tap(find.text('回本月'));
    await tester.pumpAndSettle();
    expect(find.text('回本月'), findsNothing);
    nav.back();
    expect(nav.asked, ['back']);
  });

  testWidgets('投資買進 is a ring among the others, apart from the whole '
      'budget', (tester) async {
    final book = _book(budgets: const [Budget(allInvesting, 10000)]);
    book.entries.add(trade('buy', 9000, fee: 12));
    await _show(tester, book);
    final ring = find.ancestor(
      of: find.text('投資買進'),
      matching: find.byType(BudgetLimit),
    );
    expect(
      find.descendant(of: ring, matching: find.text('988')),
      findsOneWidget,
    );
    // No whole budget: what the month spent, the purchase none of it.
    expect(find.text('1,200'), findsOneWidget);
  });

  testWidgets('the whole budget with 投資買進 in it says so', (tester) async {
    final book = _book(
      budgets: const [Budget(allSpending, 20000, investing: true)],
    );
    book.entries.add(trade('buy', 9000, fee: 12));
    await _show(tester, book);
    expect(
      find.text('已用 10,212 / 20,000 · 含投資買進', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('limits that come to more than the whole budget say by how '
      'much, this month only', (tester) async {
    await _show(
      tester,
      _book(
        budgets: const [
          Budget(allSpending, 3000),
          Budget('飲食', 2000),
          Budget('交通', 1500),
        ],
      ),
    );
    expect(find.text('合計比總預算多 500'), findsOneWidget);
    await turnPeriod(tester, -1);
    expect(find.textContaining('合計'), findsNothing);
    expect(find.text('9 月'), findsOneWidget);
  });

  testWidgets('every limit says 剩 what is left, or 超支 by how much', (
    tester,
  ) async {
    // 飲食 900 of 1,000; #旅行 300 of 200.
    await _show(tester, _book());
    for (final (name, lead) in [('飲食', '剩'), ('#旅行', '超支')]) {
      final ring = find.ancestor(
        of: find.text(name),
        matching: find.byType(BudgetLimit),
      );
      for (final words in [lead, '100']) {
        expect(
          find.descendant(of: ring, matching: find.text(words)),
          findsOneWidget,
        );
      }
    }
  });

  testWidgets('a limit nearly used up is gold and read out as 快用完, one '
      'over is red', (tester) async {
    // 飲食 900 of 1,000; #旅行 300 of 200; 交通 300 of 1,000.
    await _show(
      tester,
      _book(
        budgets: const [
          Budget('飲食', 1000),
          Budget('#旅行', 200),
          Budget('交通', 1000),
        ],
      ),
    );
    Color? ringOf(String name) => tester
        .widget<CircularProgressIndicator>(
          find.descendant(
            of: find.ancestor(
              of: find.text(name),
              matching: find.byType(BudgetLimit),
            ),
            matching: find.byType(CircularProgressIndicator),
          ),
        )
        .color;
    expect(ringOf('飲食'), Palette.gold);
    expect(ringOf('#旅行'), AppColors.negative);
    expect(ringOf('交通'), isNot(anyOf(Palette.gold, AppColors.negative)));
    expect(find.bySemanticsLabel('飲食，快用完，剩 100 元'), findsOneWidget);
    expect(find.bySemanticsLabel('#旅行，超支 100 元'), findsOneWidget);
    expect(find.bySemanticsLabel('交通，剩 700 元'), findsOneWidget);
  });

  testWidgets('a swipe goes to the month before and back', (tester) async {
    await _show(tester, _book());
    final card = find.textContaining('已用').first;
    await tester.fling(card, const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('回本月'), findsOneWidget);
    await tester.fling(card, const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('回本月'), findsNothing);
  });

  testWidgets('a swipe moves only from the design system\'s fling speed', (
    tester,
  ) async {
    await _show(tester, _book());
    final card = find.textContaining('已用').first;
    await tester.fling(card, const Offset(400, 0), Motion.flingSpeed * 0.8);
    await tester.pumpAndSettle();
    expect(find.text('回本月'), findsNothing);
    await tester.fling(card, const Offset(400, 0), Motion.flingSpeed * 1.2);
    await tester.pumpAndSettle();
    expect(find.text('回本月'), findsOneWidget);
  });

  testWidgets('with no whole budget the card says how to set one', (
    tester,
  ) async {
    calculated = 5000;
    final book = _book(budgets: const []);
    await _show(tester, book);
    expect(find.text('各項額度'), findsOneWidget);
    await tester.tap(find.text('設定預算'));
    await tester.pumpAndSettle();
    expect(find.text('總預算'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp(r'每月額度 \d')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('沒用完的留到下個月'));
    await tester.pumpAndSettle();
    final save = find.text(Words.save);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final set = book.budgetFor(allSpending);
    expect((set.limit, set.carry), (5000, true));
  });

  testWidgets('the whole budget is changed from its card; a month heading '
      'under it says what is about left', (tester) async {
    calculated = null;
    final book = _book(budgets: const [Budget(allSpending, 10000)]);
    await _show(tester, book);
    expect(find.textContaining('約剩'), findsOneWidget);
    await tester.tap(find.byTooltip('改總預算'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp(r'每月額度 \d')));
    await tester.pumpAndSettle();
    expect(find.text('總預算'), findsOneWidget);
  });

  testWidgets('a tag without a limit is picked from its chip', (tester) async {
    final book = FakeBook(
      entries: [spend('a', 100, month: 1, day: 5).copyWithYear(2025)],
      tags: const ['旅行', '家用'],
      today: DateTime.utc(2026, 10, 10),
    );
    await _show(tester, book);
    await tester.tap(find.text(Words.add));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('家用'));
    await tester.pumpAndSettle();
    expect(find.text('標籤額度'), findsOneWidget);
  });

  testWidgets('the month picker goes to another year and back', (tester) async {
    final book = FakeBook(
      entries: [spend('a', 100, month: 1, day: 5).copyWithYear(2025)],
      today: DateTime.utc(2026, 10, 10),
    );
    await _show(tester, book);
    await tester.tap(find.bySemanticsLabel('2026 年 10 月'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025 年'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2025'), findsWidgets);
    await tester.tap(find.text('2026 年'));
    await tester.pumpAndSettle();
  });

  testWidgets("the picker works a year's months out once, not on each "
      'build; again when the book or the year moves', (tester) async {
    final book = _book();
    late StateSetter rebuild;
    await tester.pumpWidget(
      onScreen(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return BudgetMonthPicker(
              book: pageBook(book),
              chosen: YearMonth(2026, 10),
              first: YearMonth(2025, 1),
              last: YearMonth(2026, 10),
            );
          },
        ),
      ),
    );
    final first = book.monthReads;
    expect(first, greaterThan(0));
    rebuild(() {});
    await tester.pump();
    expect(book.monthReads, first);
    book.setBudget('飲食', 2000);
    rebuild(() {});
    await tester.pump();
    final second = book.monthReads;
    expect(second, greaterThan(first));
    await tester.tap(find.text('2025 年'));
    await tester.pump();
    expect(book.monthReads, greaterThan(second));
  });

  testWidgets('the picker works the months out again for another book at '
      'the same revision and day', (tester) async {
    var shown = _book();
    late StateSetter rebuild;
    await tester.pumpWidget(
      onScreen(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return BudgetMonthPicker(
              book: pageBook(shown),
              chosen: YearMonth(2026, 10),
              first: YearMonth(2025, 1),
              last: YearMonth(2026, 10),
            );
          },
        ),
      ),
    );
    final other = _book();
    expect(other.revision, shown.revision);
    expect(other.today, shown.today);
    rebuild(() => shown = other);
    await tester.pump();
    expect(other.monthReads, greaterThan(0));
  });

  testWidgets('a month is picked from the year it is in', (tester) async {
    await _show(tester, _book());
    await tester.tap(find.bySemanticsLabel('2026 年 10 月'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8 月'));
    await tester.pumpAndSettle();
    expect(shownPeriod('2026 年 8 月'), findsOneWidget);
    expect(find.text('回本月'), findsOneWidget);
  });

  testWidgets('a limit is added for a category without one, and edited', (
    tester,
  ) async {
    calculated = 1500;
    final book = _book();
    await _show(tester, book);
    await tester.tap(find.text(Words.add));
    await tester.pumpAndSettle();
    expect(find.text('幫哪個設額度'), findsOneWidget);
    await tester.tap(find.text('交通').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp(r'每月額度 \d')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('90%'));
    await tester.pumpAndSettle();
    final save = find.text(Words.save);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final set = book.budgetFor('交通');
    expect((set.limit, set.warning), (1500, 90));
  });

  testWidgets('a limit taken away from its editor is put back by 復原', (
    tester,
  ) async {
    final book = _book();
    await _show(tester, book);
    await tester.tap(find.text('飲食'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('刪除額度'));
    await tester.pumpAndSettle();
    expect(book.budgets.any((b) => b.category == '飲食'), isFalse);
    await tester.tap(find.text('復原'));
    await tester.pumpAndSettle();
    expect(book.budgetFor('飲食').limit, 1000);
  });

  testWidgets("the form's bar holds this month against what the page does, "
      'a carry in included', (tester) async {
    // September left 500 of 飲食's 1,000; October spent 1,200 of 1,500.
    final book = FakeBook(
      today: DateTime.utc(2026, 10, 10),
      entries: [spend('s', 500, month: 9), spend('o', 1200)],
      budgets: const [Budget('飲食', 1000, carry: true)],
    );
    await _show(tester, book);
    expect(find.textContaining('300'), findsWidgets);
    await tester.tap(find.text('飲食'));
    await tester.pumpAndSettle();
    double filled() => tester
        .widget<FractionallySizedBox>(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_UsageBar',
            ),
            matching: find.byType(FractionallySizedBox),
          ),
        )
        .widthFactor!;
    expect(filled(), closeTo(0.8, 1e-9));
    // Without the carry the month is over its limit: the bar is full.
    await tester.tap(find.text('沒用完的留到下個月'));
    await tester.pumpAndSettle();
    expect(filled(), 1.0);
  });

  testWidgets('a month gone by says what it carried on: what was left of '
      'its own limit', (tester) async {
    // August spent 100 of 3,000: September allowed 5,900 and spent 2,000;
    // what it carries to October is 3,000 - 2,000, not 5,900 - 2,000.
    final book = _book();
    expect(book.service.allowance(book.budgetFor(allSpending), 2026, 10), 4000);
    await _show(tester, book);
    await turnPeriod(tester, -1);
    expect(find.textContaining('1,000 已加到 10 月'), findsOneWidget);
    expect(find.textContaining('3,900 已加到'), findsNothing);
  });
}
