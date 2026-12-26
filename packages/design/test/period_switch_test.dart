import 'package:design/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<(int, int)> asked;
  setUp(() => asked = []);

  Future<void> show(
    WidgetTester tester, {
    (int, int) month = (2026, 9),
    (int, int)? earliest,
    (int, int)? latest = (2026, 10),
    VoidCallback? onPick,
    double text = 1,
    double width = 360,
  }) {
    tester.view.physicalSize = Size(width, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonthSwitch(
            month: month,
            now: (2026, 10),
            earliest: earliest,
            latest: latest,
            firstYear: 2024,
            onPick: onPick,
            onChanged: asked.add,
          ),
        ),
      ),
    );
  }

  Future<void> swipe(WidgetTester tester, double by) async {
    await tester.fling(find.byType(PeriodSwitch), Offset(by, 0), 1000);
    await tester.pumpAndSettle();
  }

  testWidgets('a swipe to the right goes back, to the left on', (tester) async {
    await show(tester);
    await swipe(tester, 200);
    await swipe(tester, -200);
    expect(asked, [(2026, 8), (2026, 10)]);
  });

  testWidgets('neither past the latest nor before the earliest, and no '
      'button for either', (tester) async {
    await show(tester, month: (2026, 10), earliest: (2026, 10));
    await swipe(tester, 200);
    await swipe(tester, -200);
    expect(asked, isEmpty);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('回本月 while another month is shown', (tester) async {
    await show(tester, month: (2026, 10));
    expect(find.text('回本月'), findsNothing);
    await show(tester);
    await tester.tap(find.text('回本月'));
    expect(asked, [(2026, 10)]);
  });

  testWidgets('a tap opens the months, one of another year picked', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    expect(find.byType(MonthChoices), findsOneWidget);
    // After the latest: there, but it cannot be picked.
    await tester.tap(find.text('11 月'));
    await tester.pumpAndSettle();
    expect(find.byType(MonthChoices), findsOneWidget);
    await tester.tap(find.text('2025 年'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 月'));
    await tester.pumpAndSettle();
    expect(find.byType(MonthChoices), findsNothing);
    expect(asked, [(2025, 3)]);
  });

  testWidgets('the month shown picked again changes nothing', (tester) async {
    await show(tester);
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PeriodCard, '9 月'));
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
  });

  testWidgets('a button read in words, with a step each way as an action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var picks = 0;
    await show(tester, onPick: () => picks++);
    final month = tester.getSemantics(find.bySemanticsLabel('2026 年 9 月'));
    expect(month.hint, '選月份');
    expect(month.flagsCollection.isButton, isTrue);
    tester.semantics.tap(find.semantics.byLabel('2026 年 9 月'));
    expect(picks, 1);
    for (final name in ['上個月', '下個月']) {
      tester.semantics.customAction(
        find.semantics.byLabel('2026 年 9 月'),
        CustomSemanticsAction(label: name),
      );
    }
    expect(asked, [(2026, 8), (2026, 10)]);
    semantics.dispose();
  });

  testWidgets('one line at twice the text on 320 dp', (tester) async {
    await show(tester, text: 2, width: 320, month: (2025, 11));
    expect(tester.takeException(), isNull);
    expect(find.text('回本月'), findsOneWidget);
  });

  testWidgets("a calendar's month between its arrows, greyed out at either "
      'end; a swipe over the days steps too', (tester) async {
    var month = (2026, 9);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => MonthPager(
              month: month,
              earliest: (2026, 8),
              latest: (2026, 10),
              onChanged: (picked) => setState(() => month = picked),
              days: const SizedBox(height: 300, child: Text('days')),
            ),
          ),
        ),
      ),
    );
    List<bool> open() => [
      for (final arrow in tester.widgetList<IconButton>(
        find.byType(IconButton),
      ))
        arrow.onPressed != null,
    ];
    expect(find.text('2026 年 9 月'), findsOneWidget);
    expect(open(), [true, true]);
    await tester.tap(find.byTooltip('下個月'));
    await tester.pump();
    expect(month, (2026, 10));
    expect(open(), [true, false]);
    await tester.fling(find.text('days'), const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上個月'));
    await tester.pump();
    expect(month, (2026, 8));
    expect(open(), [false, true]);
  });

  testWidgets('a name in its place is as tall, and nothing to press', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MonthSwitch(
                month: (2026, 10),
                now: (2026, 10),
                onChanged: asked.add,
              ),
              const PeriodName('全部月份'),
            ],
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(PeriodName)).height,
      tester.getSize(find.byType(PeriodSwitch)).height,
    );
    expect(
      tester.getSemantics(find.text('全部月份')),
      isNot(isSemantics(isButton: true)),
    );
  });
}
