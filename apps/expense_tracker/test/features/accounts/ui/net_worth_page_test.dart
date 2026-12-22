import 'package:core/time/utc_days.dart' show monthsAfter;
import 'package:design/charts/trend_line.dart';
import 'package:design/controls.dart';
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/shell_pages.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/widgets/shown_amounts.dart';
import 'package:expense_tracker/src/features/accounts/model/account_settings.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_trend.dart'
    show TrendRange;
import 'package:expense_tracker/src/features/accounts/ui/accounts.dart';
import 'package:expense_tracker/src/features/accounts/ui/net_worth_change.dart';
import 'package:expense_tracker/src/features/accounts/ui/net_worth_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/places.dart' show go;

Nav navTo(void Function(AppRoute) open, {VoidCallback? back}) => Nav(
  open: open,
  back: back ?? () {},
  compose: ({type = EntryType.expense, entry, draft}) async {},
  showEntry: (_) {},
);

void main() {
  final today = day(2026, 10, 20);

  /// A year of saving NT$10,000 a month from NT$350,000, NT$470,000 now.
  Ledger saver({List<Entry> more = const []}) => ledgerOf(
    today: today,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 350000)],
    entries: [
      for (var m = 0; m < 12; m++)
        entryOf(
          'pay$m',
          DateTime.utc(2025, 11 + m, 1),
          EntryType.income,
          10000,
          'bank',
        ),
      ...more,
    ],
  );

  Future<void> open(
    WidgetTester tester,
    Ledger ledger, {
    AccountSettings? settings,
  }) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: netWorthPage(ledger, navTo((_) {}), settings)),
      ),
    );
    await tester.pumpAndSettle();
  }

  TrendLine line(WidgetTester tester) =>
      tester.widget<TrendLine>(find.byType(TrendLine));
  Future<void> pick(WidgetTester tester, TrendRange range) async {
    tester.widget<Segments>(find.byType(Segments)).onChanged(range.index);
    await tester.pumpAndSettle();
  }

  testWidgets('the total is the figure of 帳戶, the change its line\'s two '
      'ends, and the parts add up to it, over every range', (tester) async {
    final ledger = demoLedger();
    final balances = ledger.balanceService;
    await open(tester, ledger);
    final net = balances.netWorth(ledger.today).net;
    for (final range in TrendRange.values) {
      await pick(tester, range);
      expect(find.text(ledger.money(net)), findsOneWidget);
      final points = line(tester).points;
      expect(points.last, (day: ledger.today, value: net));
      if (range.months case final months?) {
        expect(points.first.day, monthsAfter(ledger.today, -months));
      }
      final moved = net - balances.netWorthAt(points.first.day);
      expect(
        find.text('${range.over} ${ledger.moneySigned(moved)}'),
        findsOneWidget,
      );
      expect(
        tester.widget<WorthReasons>(find.byType(WorthReasons)).change.total,
        moved,
      );
      expect(find.text('${range.over}合計'), findsOneWidget);
    }
  });

  testWidgets('the card on 帳戶 opens the page: all of it one button, read '
      'out with its figures in words', (tester) async {
    AppRoute? opened;
    final ledger = saver();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: AccountsPage(ledger: ledger, nav: navTo((r) => opened = r)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel('淨資產走勢，470,000 元，比上月底 正 10,000 元，資產 470,000 元'),
      findsOneWidget,
    );
    semantics.dispose();
    await go(tester, ['淨資產走勢']);
    expect(opened, AppRoutes.netWorth);
  });

  testWidgets('the ruler: passed with their months, the next with about '
      'when, the one after; the chart shows the next dashed', (tester) async {
    await open(tester, saver());
    expect(find.text('離 50萬 還差'), findsOneWidget);
    expect(find.text('30,000'), findsOneWidget);
    expect(find.text('約 3 個月後，2027 年 1 月'), findsOneWidget);
    expect(find.text('照近 11 個月的速度，每月約多 10,000'), findsOneWidget);
    // Above 300,000 from the start; 400,000 on 1 March.
    expect(find.text('記帳前'), findsOneWidget);
    expect(find.text('2026/3'), findsOneWidget);
    expect(find.text('約 2027/1'), findsOneWidget);
    expect(find.text('60萬'), findsOneWidget);
    expect(line(tester).goal, 500000);
    expect(find.text('下一個里程碑 50萬'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    for (final said in [
      '300,000 元，開始記帳前就有了',
      '400,000 元，2026 年 3 月達成',
      '下一個 500,000 元，約 2027 年 1 月',
      '再來 600,000 元',
    ]) {
      expect(find.bySemanticsLabel(said), findsOneWidget, reason: said);
    }
    semantics.dispose();
  });

  testWidgets('改目標 sets how far apart they are, and is kept; one typed is '
      'held to whole 萬', (tester) async {
    final settings = AccountSettings();
    await open(tester, saver(), settings: settings);
    await go(tester, ['改目標']);
    expect(find.text('每 10萬 · 目前'), findsOneWidget);
    expect(find.text('每 5萬'), findsOneWidget);
    // 每 100萬.
    await tester.tap(find.byKey(Keys.choice(4)));
    await tester.pumpAndSettle();
    expect(settings.milestoneStep, 1000000);
    expect(find.text('離 100萬 還差'), findsOneWidget);
    expect(find.text('530,000'), findsOneWidget);
    // Far above the line: the ruler says it, the chart keeps its shape.
    expect(line(tester).goal, isNull);
    expect(find.text('下一個里程碑 100萬'), findsNothing);

    await go(tester, ['改目標']);
    await tester.tap(find.byKey(Keys.choice(5)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.calc('C')));
    for (final key in ['8', '0', '0', '000']) {
      await tester.tap(find.byKey(Keys.calc(key)));
    }
    await tester.pump();
    await tester.tap(find.byKey(Keys.calc(Words.done)));
    await tester.pumpAndSettle();
    expect(settings.milestoneStep, 800000);
    expect(find.text('離 80萬 還差'), findsOneWidget);
    // Its own row in the choices now, marked.
    await go(tester, ['改目標']);
    expect(find.text('每 80萬 · 目前'), findsOneWidget);
  });

  testWidgets('no growth, or a book too young: said plainly, no month made '
      'up', (tester) async {
    final flat = ledgerOf(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 90000)],
      entries: [
        entryOf('old', day(2024, 1, 5), EntryType.income, 500, 'bank'),
        entryOf('eat', day(2026, 9, 5), EntryType.expense, 1500, 'bank'),
      ],
    );
    await open(tester, flat);
    expect(find.text('近一年沒什麼增加，先不估時間'), findsOneWidget);
    expect(find.text('下一個'), findsOneWidget);

    await open(tester, ledgerOf(today: today));
    expect(find.text('記帳滿一個月，就能估大約還要多久'), findsOneWidget);
    expect(find.text('離 10萬 還差'), findsOneWidget);
  });

  testWidgets('股價漲跌 says so when there is no close from the start of the '
      'range', (tester) async {
    final ledger = demoLedger();
    final from = monthsAfter(ledger.today, -1);
    final held = ledger.balanceService.unpricedOn(from);
    expect(held, greaterThan(0));
    await open(tester, ledger);
    expect(find.textContaining('有 $held 檔沒有當時的收盤價'), findsOneWidget);
    expect(find.textContaining('已扣掉買賣股票'), findsNothing);
  });

  testWidgets('the three parts always show; the others only when they '
      'moved something', (tester) async {
    await open(tester, saver());
    for (final label in ['收支結餘', '股價漲跌', '對帳調整']) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in ['匯率變動', '分期還沒請款', '分期陸續請款', '不計入的帳戶']) {
      expect(find.text(label), findsNothing);
    }
    expect(find.text('近 1 個月合計'), findsOneWidget);
  });

  testWidgets('with amounts hidden, neither the figures nor the milestones '
      'are written', (tester) async {
    final ledger = saver()..amounts.toggle();
    await open(tester, ledger);
    expect(find.textContaining('萬'), findsNothing);
    expect(find.textContaining('470'), findsNothing);
    expect(line(tester).hidden, isTrue);
    await go(tester, ['改目標']);
    expect(find.textContaining('還差 30,000'), findsNothing);
  });

  testWidgets('an entry written while it is open moves its figures', (
    tester,
  ) async {
    final ledger = saver();
    await open(tester, ledger);
    ledger.entryCommands.add(
      entryOf('eat', today, EntryType.expense, 1234, 'bank'),
    );
    await tester.pumpAndSettle();
    expect(find.text('468,766'), findsWidgets);
    expect(find.text('近 1 個月 +8,766'), findsOneWidget);
  });

  test('the grid: a few lines on round figures', () {
    expect(gridStep(400000, 500000), 20000);
    expect(gridStep(300000, 500000), 50000);
    expect(gridStep(0, 1000000), 200000);
    expect(gridStep(120000, 120000), 1000);
    expect(gridStep(-500000, 1200000), 500000);
  });
}
