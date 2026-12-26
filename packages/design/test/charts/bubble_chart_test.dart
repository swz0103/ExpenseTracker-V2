import 'package:design/charts/bubble_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Object> opened;
  late int built;
  setUp(() {
    opened = [];
    built = 0;
  });

  Bubble bubble(String id, int amount, {bool opens = true}) => Bubble(
    id: id,
    amount: amount,
    label: '$id 說明',
    spoken: '$amount 元',
    onTap: opens ? () => opened.add(id) : null,
    build: (radius) => Builder(
      builder: (context) {
        built++;
        return ColoredBox(color: Colors.teal, key: ValueKey('drawn $id'));
      },
    ),
  );

  Future<void> show(
    WidgetTester tester,
    List<Bubble> bubbles, {
    bool still = false,
    GestureDragEndCallback? onPage,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: Scaffold(
            body: GestureDetector(
              onHorizontalDragEnd: onPage,
              child: ListView(
                children: [
                  SizedBox(width: 320, child: BubbleChart(bubbles: bubbles)),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  final three = [
    bubble('房租', 400),
    bubble('飲食', 200),
    bubble('其他', 100, opens: false),
  ];
  Rect rect(WidgetTester tester, String id) =>
      tester.getRect(find.byKey(ValueKey('drawn $id')));

  testWidgets('they come up, sway without building again, and stand still '
      'after a few seconds', (tester) async {
    await show(tester, three);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final early = rect(tester, '房租').width;
    final once = built;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(rect(tester, '房租').width, greaterThan(early));
    final swaying = rect(tester, '房租').center;
    expect(built, once);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    final home = rect(tester, '房租').center;
    expect((swaying - home).distance, inExclusiveRange(0, 3));
  });

  testWidgets('the one tapped gives a little and comes back', (tester) async {
    await show(tester, three);
    await tester.pumpAndSettle();
    final home = rect(tester, '房租');
    await tester.tapAt(home.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      rect(tester, '房租').width,
      inExclusiveRange(home.width * 0.9, home.width * 0.98),
    );
    expect(rect(tester, '飲食').width, greaterThan(0));
    await tester.pumpAndSettle();
    expect(rect(tester, '房租'), home);
  });

  testWidgets('a tap opens the one it falls on, not the one that only '
      'gathers the rest', (tester) async {
    await show(tester, three);
    await tester.pumpAndSettle();
    await tester.tapAt(rect(tester, '飲食').center);
    await tester.pumpAndSettle();
    await tester.tapAt(rect(tester, '其他').center);
    await tester.pumpAndSettle();
    expect(opened, ['飲食']);
  });

  testWidgets('a swipe over them is the page\'s, and moves none', (
    tester,
  ) async {
    var turned = 0;
    await show(tester, three, onPage: (_) => turned++);
    await tester.pumpAndSettle();
    final home = rect(tester, '房租');
    await tester.flingFrom(home.center, const Offset(150, 0), 900);
    await tester.pumpAndSettle();
    expect(turned, 1);
    expect(rect(tester, '房租'), home);
    expect(opened, isEmpty);
  });

  testWidgets('with other amounts, those that stay glide to their new size', (
    tester,
  ) async {
    await show(tester, three);
    await tester.pumpAndSettle();
    final before = rect(tester, '飲食');
    await show(tester, [bubble('飲食', 900), bubble('交通', 100)]);
    await tester.pump();
    expect(rect(tester, '飲食').width, closeTo(before.width, 1));
    await tester.pumpAndSettle();
    expect(rect(tester, '飲食').width, greaterThan(before.width + 10));
    expect(find.byKey(const ValueKey('drawn 房租')), findsNothing);
  });

  testWidgets('with motion off they stand still from the first, and still '
      'open', (tester) async {
    await show(tester, three, still: true);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    final home = rect(tester, '房租');
    expect(home.width, greaterThan(50));
    await tester.tapAt(home.center);
    await tester.pumpAndSettle();
    expect(opened, ['房租']);
  });

  testWidgets('each is read where it rests, and opens from there', (
    tester,
  ) async {
    await show(tester, three);
    await tester.pumpAndSettle();
    final food = tester.getSemantics(find.bySemanticsLabel(RegExp('飲食 說明')));
    expect(food.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.tap,
        nodeId: food.id,
        viewId: tester.view.viewId,
      ),
    );
    await tester.pumpAndSettle();
    expect(opened, ['飲食']);
    final rest = tester.getSemantics(find.bySemanticsLabel(RegExp('其他 說明')));
    expect(rest.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
  });
}
