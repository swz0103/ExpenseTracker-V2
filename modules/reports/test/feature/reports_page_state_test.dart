import 'package:design/words/words.dart';
import 'package:design/charts/bubble_chart.dart' show BubbleChart;
import 'package:design/design_system.dart' show BigSegments;
import 'package:design/period_picker.dart' show PeriodCard;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/feature/category_bubbles.dart'
    show CategoryBubble;
import 'package:ledger_reports/src/feature/period_charts.dart' show PeriodBars;
import 'package:ledger_reports/src/feature/report_book.dart' show ReportBook;
import 'package:ledger_reports/src/feature/report_blocks.dart' show ReportHero;
import 'package:ledger_reports/src/feature/reports.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';
import '../support/period.dart';

DateTime d(int m, int day, [int y = 2026]) => DateTime.utc(y, m, day);

/// A year of a small book: income, spending under three categories, a
/// refund, tags, merchants, last year's and a 預定 entry.
FakeReads year({bool holdings = true}) => FakeReads(
  [
    earn(d(1, 5), 50000),
    earn(d(9, 5), 50000),
    spend(d(2, 3), 3000, '飲食', merchant: '早餐店', tags: ['上班']),
    spend(d(9, 9), 1200, '飲食', merchant: '早餐店'),
    spend(d(9, 10), 9000, '房租', merchant: '房東'),
    spend(d(10, 1), 10, '交通'),
    spend(d(10, 2), 10, '購物'),
    spend(d(10, 3), 10, '娛樂'),
    refund(d(10, 4), 500, '服飾'),
    spend(d(9, 5, 2025), 700, '飲食'),
    spend(d(12, 25), 4000, '房租'),
  ],
  today: d(10, 31),
  parents: {'早餐': '飲食'},
  hasHoldings: holdings,
);

void main() {
  // The test font is wider than the app's: a range's header is given room.
  Future<FakeNav> show(
    WidgetTester tester,
    FakeReads reads, {
    double width = 360,
  }) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final nav = FakeNav();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(book: bookOf(reads), nav: nav),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return nav;
  }

  testWidgets('each tab of a year, and back', (tester) async {
    final nav = await show(tester, year());
    expect(find.text('財務報表'), findsOneWidget);
    expect(shownPeriod('2026 年'), findsOneWidget);
    expect(find.textContaining('預定 1 筆'), findsOneWidget);
    expect(find.textContaining('用最近的收盤價'), findsOneWidget);
    // October is under way: the average is of the months already over.
    expect(find.text('平均每月支出'), findsOneWidget);
    for (final tab in ['分類', '比較', '習慣', '收支']) {
      await tester.tap(find.text(tab).first);
      await tester.pumpAndSettle();
    }
    expect(find.text('年度總結'), findsNothing);
    await tester.tap(find.text('習慣').first);
    await tester.pumpAndSettle();
    expect(find.text('年度總結'), findsOneWidget);
    await tester.tap(find.byTooltip('返回').first, warnIfMissed: false);
    await tester.pageBack().catchError((_) {});
    expect(nav.asked, isNotEmpty);
  });

  testWidgets('收支 of a book with no records says so, and names no month '
      'as 支出最高', (tester) async {
    await show(tester, FakeReads(const [], today: d(10, 31)));
    expect(find.text('這段時間沒有紀錄'), findsOneWidget);
    expect(find.text('支出最高'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('1 月'), findsNothing);
  });

  testWidgets('分類: the smallest together do not open; a category does, '
      'and its entries open', (tester) async {
    final nav = await show(tester, year(holdings: false));
    await tester.tap(find.text('分類').first);
    await tester.pumpAndSettle();
    expect(find.text('服飾 退款 −500'), findsOneWidget);
    final bubbles = tester.widget<BubbleChart>(find.byType(BubbleChart));
    expect(bubbles.bubbles.first.label, startsWith('房租 '));
    for (final bubble in bubbles.bubbles) {
      expect(bubble.onTap == null, bubble.label.startsWith('其他 '));
    }
    await tester.tap(find.byType(CategoryBubble).first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('row ').first);
    await tester.pumpAndSettle();
    expect(nav.asked.single, startsWith('show '));
  });

  testWidgets('each span, a step back and forth', (tester) async {
    await show(tester, year());
    for (final span in ['月', '季', '年']) {
      await tester.tap(find.text(span).first);
      await tester.pumpAndSettle();
    }
    await turnPeriod(tester, -1);
    expect(shownPeriod('2025 年'), findsOneWidget);
    // A year gone by: every month is over.
    expect(find.text('平均每月支出'), findsOneWidget);
    await turnPeriod(tester, 1);
    expect(shownPeriod('2026 年'), findsOneWidget);
  });

  /// The tab chosen under the sums.
  int tabOpen(WidgetTester tester) =>
      tester.widget<BigSegments>(find.byType(BigSegments)).selected;

  testWidgets('a swipe from the tabs down moves to the tab beside, and '
      'nowhere past the last; the period stays', (tester) async {
    await show(tester, year());
    final tabs = find.text('比較').first;
    Future<void> swipe(int by, Finder from) async {
      await tester.fling(from, Offset(-200.0 * by, 0), 1000);
      await tester.pumpAndSettle();
    }

    await swipe(-1, tabs);
    expect(tabOpen(tester), 0);
    await swipe(1, find.text('平均每月支出'));
    expect(tabOpen(tester), 1);
    await swipe(1, find.byType(BubbleChart));
    expect(tabOpen(tester), 2);
    await swipe(1, tabs);
    await swipe(1, tabs);
    expect(tabOpen(tester), 3);
    await swipe(-1, tabs);
    expect(tabOpen(tester), 2);
    expect(shownPeriod('2026 年'), findsOneWidget);
    // The sums over them are the period's: a swipe there turns that.
    await swipe(-1, find.byType(ReportHero));
    expect(shownPeriod('2025 年'), findsOneWidget);
    expect(tabOpen(tester), 2);
    // The bars are read by a finger, not turned by it.
    await swipe(-1, tabs);
    await swipe(-1, tabs);
    await swipe(1, find.byType(PeriodBars).first);
    expect(tabOpen(tester), 0);
  });

  testWidgets('swiped from far down a tab, the next is shown from its '
      'top', (tester) async {
    await show(tester, year());
    tester.view.physicalSize = const Size(360, 480);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ReportHero), const Offset(0, -900));
    await tester.pumpAndSettle();
    final page = tester.getRect(find.byType(Scrollable).first);
    final tabs = find.byType(BigSegments, skipOffstage: false);
    expect(tester.getRect(tabs).bottom, lessThan(page.top));
    await tester.flingFrom(
      Offset(page.center.dx, page.bottom - 12),
      const Offset(-200, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(tabOpen(tester), 1);
    expect(tester.getRect(tabs).top, closeTo(page.top, 0.5));
  });

  testWidgets('存成圖片 where the phone can save', (tester) async {
    final reads = year();
    var asked = false;
    final nav = FakeNav()
      ..save = (name, bytes) async {
        asked = true;
        return true;
      };
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(book: bookOf(reads), nav: nav),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('存成圖片'));
      await _until(() => asked);
      // The note asked for, a turn after the save.
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    expect(errors, isEmpty);
    expect(find.text('已存成圖片'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('an empty book says there is nothing', (tester) async {
    await show(tester, FakeReads(const [], today: d(10, 31)));
    await tester.tap(find.text('分類').first);
    await tester.pumpAndSettle();
    expect(find.text('這段時間沒有紀錄'), findsOneWidget);
  });

  testWidgets('存成圖片 that fails is kept in the log and said', (tester) async {
    errors.clear();
    final nav = FakeNav()..save = (name, bytes) async => throw StateError('滿了');
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(book: bookOf(year()), nav: nav),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('存成圖片'));
      await _until(() => errors.isNotEmpty);
    });
    await tester.pump();
    expect(errors, ['存成圖片']);
    expect(find.textContaining('沒有存成圖片'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    errors.clear();
  });

  testWidgets('its name picks another month, quarter or year; put away, it '
      'stays, and one tap goes back', (tester) async {
    await show(tester, year());
    Finder card(String name) => find.widgetWithText(PeriodCard, name);
    Future<void> pick(String span, String name) async {
      await tester.tap(find.text(span).first);
      await tester.pumpAndSettle();
      await openPeriods(tester);
      await tester.tap(card(name));
      await tester.pumpAndSettle();
      expect(card(name), findsNothing);
    }

    await pick('年', '2025 年');
    expect(shownPeriod('2025 年'), findsOneWidget);
    await tester.tap(find.text('回今年'));
    await tester.pumpAndSettle();
    expect(shownPeriod('2026 年'), findsOneWidget);
    await pick('季', '第 1 季');
    expect(shownPeriod('2026 年 第 1 季'), findsOneWidget);
    await pick('月', '2 月');
    expect(shownPeriod('2026 年 2 月'), findsOneWidget);
    // One that has not started is not to be picked.
    await openPeriods(tester);
    expect(tester.widget<PeriodCard>(card('11 月')).onTap, isNull);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(shownPeriod('2026 年 2 月'), findsOneWidget);
  });

  testWidgets('with large words each tab still tells it all', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // The test font is half as wide again as the app's.
    await show(tester, year(), width: 760);
    for (final tab in ['收支', '分類', '比較', '習慣']) {
      await tester.tap(find.text(tab).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('自訂 picks a run of days; leaving it keeps the period', (
    tester,
  ) async {
    await show(tester, year(), width: 600);
    await tester.tap(find.text('自訂').first);
    await tester.pumpAndSettle();
    expect(find.text('報表期間'), findsOneWidget);
    await tester.tap(find.text('本月'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Words.done));
    await tester.pumpAndSettle();
    expect(find.textContaining('2026/10 –'), findsWidgets);
    // The period's label opens it again; left, nothing changes.
    await tester.tap(find.textContaining('2026/10 –').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(Words.cancel));
    await tester.pumpAndSettle();
    expect(find.textContaining('2026/10 –'), findsWidgets);
  });

  testWidgets('比較 against 自訂 picks the other run of days', (tester) async {
    await show(tester, year());
    await tester.tap(find.text('比較').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('自訂').last);
    await tester.pumpAndSettle();
    expect(find.text('要比較的期間'), findsOneWidget);
    await tester.tap(find.text('本月'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Words.done));
    await tester.pumpAndSettle();
    expect(find.text('要比較的期間'), findsNothing);
  });

  testWidgets('a bar tapped reads its stretch out; again, it lets go', (
    tester,
  ) async {
    await show(tester, year());
    final bars = find.byType(PeriodBars).first;
    final box = tester.getRect(bars);
    // September, the ninth of twelve months.
    final september = Offset(box.left + box.width * 8.5 / 12, box.center.dy);
    await tester.tapAt(september);
    await tester.pumpAndSettle();
    expect(find.textContaining('9 月'), findsWidgets);
    await tester.tapAt(september);
    await tester.pumpAndSettle();
  });

  testWidgets('a drag across the bars builds only the chart and its '
      'reading', (tester) async {
    await show(tester, year());
    final rebuilt = <String, int>{};
    var all = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      all++;
      final type = e.widget.runtimeType.toString();
      rebuilt[type] = (rebuilt[type] ?? 0) + 1;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    final box = tester.getRect(find.byType(PeriodBars).first);
    final finger = await tester.startGesture(
      Offset(box.left + 4, box.center.dy),
    );
    for (var i = 0; i < 40; i++) {
      await finger.moveBy(Offset((box.width - 8) / 40, 0));
      await tester.pump();
    }
    await finger.up();
    await tester.pump();
    debugOnRebuildDirtyWidget = null;
    // Ten months behind today, each picked once on the way across.
    final picks = rebuilt['ReportReadout'] ?? 0;
    expect(picks, inInclusiveRange(9, 10));
    expect(all, lessThanOrEqualTo(60 * picks));
    for (final still in [
      'ReportHero',
      'Segments',
      'PeriodSwitch',
      'CardGrid',
    ]) {
      expect(rebuilt[still] ?? 0, 0, reason: still);
    }
    expect(find.textContaining('10 月'), findsWidgets);
  });

  testWidgets('a category of refunds only stands as its own row', (
    tester,
  ) async {
    await show(
      tester,
      FakeReads([
        earn(d(10, 1), 1000),
        refund(d(10, 4), 500, '服飾'),
      ], today: d(10, 31)),
    );
    await tester.tap(find.text('分類').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('服飾 退款 −500'));
    await tester.pumpAndSettle();
    expect(find.textContaining('row '), findsOneWidget);
  });

  test('a book made anew of the same parts is the same book, so the '
      'page keeps its report across rebuilds', () {
    final reads = year();
    final view = FakeView(reads);
    final one = ReportBook(reads, view, looks);
    expect(ReportBook(reads, view, looks), one);
    expect(ReportBook(reads, view, looks).hashCode, one.hashCode);
    expect(ReportBook(year(), view, looks), isNot(one));
  });
}

/// Waits in real time until [done]: the picture is drawn off the test's
/// clock, and takes what the host takes, so the test waits on what it
/// expects rather than for a set time a busy host may overrun.
Future<void> _until(bool Function() done) async {
  final waited = Stopwatch()..start();
  while (!done()) {
    if (waited.elapsed > const Duration(minutes: 2)) fail('never done');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
