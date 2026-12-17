import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/feature/budgets_page.dart';
import 'package:ledger_budgets/src/feature/month_line.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';

// The month row of 預算管理 on a phone: the month and the two round
// buttons on one line, 回到本月 between them when there is room, under
// them when not; at large text, wrapped but never cut or overflowing.

FakeBook _book() => FakeBook(
  today: DateTime.utc(2026, 10, 10),
  entries: [spend('a', 900), spend('c', 2000, month: 9)],
  budgets: [const Budget(allSpending, 3000)],
);

/// The page on a phone [width] logical pixels wide, its text at [scale].
Future<void> _show(WidgetTester tester, double width, double scale) async {
  tester.view.physicalSize = Size(width * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    onScreen(BudgetsPage(book: pageBook(_book()), nav: FakeNav())),
  );
  await tester.pumpAndSettle();
}

/// The vertical middle of what [finder] finds first.
double _middle(WidgetTester tester, Finder finder) =>
    tester.getCenter(finder.first).dy;

void main() {
  for (final width in [360.0, 390.0]) {
    testWidgets('$width wide: the arrows stay on the month\'s line, this '
        'month or another', (tester) async {
      await _show(tester, width, 1);
      final back = find.byTooltip(Words.previousMonth);
      final next = find.byTooltip(Words.nextMonth);
      expect(_middle(tester, back), _middle(tester, find.text('10 月')));
      expect(_middle(tester, next), _middle(tester, find.text('10 月')));
      await tester.tap(back.first);
      await tester.pumpAndSettle();
      final month = find.text('9 月');
      expect(find.text('回到本月'), findsOneWidget);
      expect(_middle(tester, back), _middle(tester, month));
      expect(_middle(tester, next), _middle(tester, month));
      // Each whole on the screen.
      for (final f in [back, next, find.text('回到本月'), month]) {
        final box = tester.getRect(f.first);
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(width));
      }
      // 回到本月 beside the month when it fits, else alone under it.
      final line = tester.renderObject<RenderMonthLine>(find.byType(MonthLine));
      final today = _middle(tester, find.text('回到本月'));
      if (line.asideBeside) {
        expect(today, _middle(tester, month));
      } else {
        expect(
          tester.getRect(find.text('回到本月')).top,
          greaterThan(tester.getRect(back.first).bottom),
        );
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('回到本月'));
      await tester.pumpAndSettle();
      expect(find.text('10 月'), findsOneWidget);
    });
  }

  testWidgets('390 wide: 回到本月 fits beside the month', (tester) async {
    await _show(tester, 390, 1);
    await tester.tap(find.byTooltip(Words.previousMonth).first);
    await tester.pumpAndSettle();
    expect(
      tester.renderObject<RenderMonthLine>(find.byType(MonthLine)).asideBeside,
      isTrue,
    );
  });

  for (final width in [360.0, 390.0]) {
    testWidgets('$width wide at 200% text: wrapped, never cut or overflowing', (
      tester,
    ) async {
      await _show(tester, width, 2);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip(Words.previousMonth).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final f in [
        find.byTooltip(Words.previousMonth),
        find.byTooltip(Words.nextMonth),
        find.text('回到本月'),
        find.text('9 月'),
      ]) {
        final box = tester.getRect(f.first);
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(width));
      }
      // The arrows still beside the month, not under 回到本月.
      expect(
        tester.getRect(find.byTooltip(Words.previousMonth).first).top,
        lessThan(tester.getRect(find.text('回到本月')).top),
      );
    });
  }

  group('review 118, R118-9: measured as well as laid out', () {
    MonthLine line({bool aside = true}) => MonthLine(
      month: const SizedBox(width: 80, height: 30),
      aside: aside ? const SizedBox(width: 60, height: 20) : null,
      arrows: const SizedBox(width: 50, height: 40),
    );
    Widget app(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(alignment: Alignment.topLeft, child: child),
    );

    testWidgets('of no bound on its width: as wide as one line', (
      tester,
    ) async {
      await tester.pumpWidget(app(UnconstrainedBox(child: line())));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(MonthLine)), const Size(198, 40));
      await tester.pumpWidget(app(UnconstrainedBox(child: line(aside: false))));
      expect(tester.getSize(find.byType(MonthLine)), const Size(130, 40));
    });

    testWidgets('in an IntrinsicHeight and an IntrinsicWidth', (tester) async {
      await tester.pumpWidget(
        app(SizedBox(width: 150, child: IntrinsicHeight(child: line()))),
      );
      expect(tester.takeException(), isNull);
      // Too narrow for the aside beside the month: under them.
      expect(tester.getSize(find.byType(MonthLine)), const Size(150, 60));
      await tester.pumpWidget(app(IntrinsicWidth(child: line())));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(MonthLine)).width, 198);
    });

    testWidgets('its dry size is the size it is laid out at', (tester) async {
      for (final width in [100.0, 150.0, 300.0]) {
        await tester.pumpWidget(app(SizedBox(width: width, child: line())));
        final box = tester.renderObject<RenderMonthLine>(
          find.byType(MonthLine),
        );
        expect(
          box.getDryLayout(BoxConstraints(maxWidth: width)),
          box.size,
          reason: '$width wide',
        );
        expect(box.getMinIntrinsicHeight(width), box.size.height);
      }
    });

    testWidgets('its least width is the month and arrows, or the aside', (
      tester,
    ) async {
      await tester.pumpWidget(app(line()));
      final box = tester.renderObject<RenderMonthLine>(find.byType(MonthLine));
      expect(box.getMinIntrinsicWidth(double.infinity), 130);
      await tester.pumpWidget(
        app(
          MonthLine(
            month: const SizedBox(width: 20, height: 30),
            aside: const SizedBox(width: 90, height: 20),
            arrows: const SizedBox(width: 30, height: 40),
          ),
        ),
      );
      expect(box.getMinIntrinsicWidth(double.infinity), 90);
    });

    testWidgets('a new gap lays it out again', (tester) async {
      MonthLine spaced(double gap) => MonthLine(
        gap: gap,
        month: const SizedBox(width: 80, height: 30),
        aside: const SizedBox(width: 60, height: 20),
        arrows: const SizedBox(width: 50, height: 40),
      );
      await tester.pumpWidget(app(UnconstrainedBox(child: spaced(8))));
      expect(tester.getSize(find.byType(MonthLine)).width, 198);
      await tester.pumpWidget(app(UnconstrainedBox(child: spaced(20))));
      expect(tester.getSize(find.byType(MonthLine)).width, 210);
      await tester.pumpWidget(app(UnconstrainedBox(child: spaced(20))));
      expect(tester.getSize(find.byType(MonthLine)).width, 210);
    });
  });
}
