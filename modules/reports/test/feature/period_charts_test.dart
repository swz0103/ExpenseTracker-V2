import 'dart:math';
import 'dart:ui' show Paragraph, SemanticsAction;

import 'package:design/paint.dart';
import 'package:design/theme.dart' show Shade;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderCustomPaint;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/feature/period_charts.dart';

void main() {
  testWidgets('the bars of the stretches pick one when tapped', (tester) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PeriodBars(
            buckets: const [
              PeriodBucket('1', 300, 100),
              PeriodBucket('2', 0, 500),
              PeriodBucket('3', 0, 0, ahead: true),
            ],
            selected: null,
            onSelect: (i) => picked = i,
          ),
        ),
      ),
    );
    await tester.tapAt(tester.getCenter(find.byType(PeriodBars)));
    expect(picked, isNotNull);
  });

  testWidgets(
    'a screen reader reaches each stretch with its figures; a stretch '
    'ahead is not read',
    (tester) async {
      final semantics = tester.ensureSemantics();
      int? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PeriodBars(
              buckets: const [
                PeriodBucket('9 月', 300, 100),
                PeriodBucket('10 月', 0, 500),
                PeriodBucket('11 月', 0, 0, ahead: true),
              ],
              selected: null,
              onSelect: (i) => picked = i,
              spoken: (b) => '${b.label}，收入 ${b.income}，支出 ${b.expense}',
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('9 月，收入 300，支出 100'), findsOneWidget);
      expect(find.bySemanticsLabel('10 月，收入 0，支出 500'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^11 月')), findsNothing);
      // Read, not pressed: a column is narrower than a finger's target.
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^10 月')));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      // A finger still reaches the bars under the nodes.
      await tester.tapAt(
        tester.getTopLeft(find.byType(PeriodBars)) + const Offset(5, 50),
      );
      expect(picked, 0);
      semantics.dispose();
    },
  );

  test('R92-8: a stretch whose refunds outweigh its spending has no bar '
      'below the baseline', () {
    expect(barHeight(-500, 1000, 100), 0);
    expect(barHeight(0, 1000, 100), 0);
    expect(barHeight(500, 1000, 100), 50);
    expect(barHeight(500, 0, 100), 0);
  });

  testWidgets('R92-8: dragging over no stretches chooses none and does not '
      'throw', (tester) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PeriodBars(
            buckets: const [],
            selected: null,
            onSelect: (i) => picked = i,
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(PeriodBars));
    await tester.dragFrom(center, const Offset(40, 0));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(picked, isNull);
  });

  testWidgets('R92-8: refunds outweighing a week paint without throwing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PeriodBars(
            buckets: const [
              PeriodBucket('1', 300, -800),
              PeriodBucket('2', 0, 500),
            ],
            selected: null,
            onSelect: (_) {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  /// [n] months as the chart takes them, in a window [width] wide.
  Future<void> bars(
    WidgetTester tester,
    int n, {
    double width = 800,
    int? Function()? selected,
    ValueChanged<int?>? onSelect,
  }) async {
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => PeriodBars(
              buckets: [
                for (var i = 0; i < n; i++)
                  PeriodBucket('${i % 12 + 1}月', 1000 + i, 800 + i),
              ],
              worth: [for (var i = 0; i < n; i++) 100000 + i * 10],
              selected: selected?.call(),
              onSelect: (i) => set(() => onSelect?.call(i)),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('R155-3: the labels are laid out once, not on every frame of '
      'the bars growing or of a drag', (tester) async {
    final laidOut = debugLaidOutText = [];
    addTearDown(() => debugLaidOutText = null);
    int? picked;
    await bars(tester, 12, selected: () => picked, onSelect: (i) => picked = i);
    var frames = 0;
    tester.binding.addPersistentFrameCallback((_) => frames++);
    await tester.pumpAndSettle();
    expect(frames, greaterThan(2));
    // The twelve, and none again as the bars grow.
    expect(laidOut, hasLength(12));
    final box = tester.getRect(find.byType(PeriodBars));
    final finger = await tester.startGesture(
      box.centerLeft + const Offset(2, 0),
    );
    for (var i = 0; i < 40; i++) {
      await finger.moveBy(Offset((box.width - 4) / 40, 0));
      await tester.pump();
    }
    await finger.up();
    await tester.pump();
    expect(picked, 11);
    // Each month picked once more, in bold.
    expect(laidOut.length, lessThanOrEqualTo(2 * 12));
    // A theme changed draws them again in its colours.
    final before = laidOut.length;
    Shade.show(dark: true);
    addTearDown(() => Shade.show(dark: false));
    await tester.pump();
    expect(laidOut.length, greaterThan(before));
    // Let go of with the chart.
    await tester.pumpWidget(const SizedBox());
    expect(laidOut.where((p) => !p.debugDisposed), isEmpty);
  });

  testWidgets('R155-3: ten years of months label no more of them than fit '
      'without running into each other, the one picked always', (tester) async {
    const n = 120;
    const picked = 57;
    await bars(tester, n, width: 360, selected: () => picked);
    await tester.pumpAndSettle();
    final labels = labelsDrawn(tester)
      ..sort((a, b) => a.left.compareTo(b.left));
    final widest = labels.map((l) => l.width).reduce(max);
    final room = tester.getSize(find.byType(PeriodBars)).width;
    expect(labels.length, lessThanOrEqualTo((room / widest).ceil()));
    expect(labels.length, greaterThan(3));
    // None over another.
    for (var i = 1; i < labels.length; i++) {
      expect(labels[i].left, greaterThanOrEqualTo(labels[i - 1].right - 0.5));
    }
    // The month picked is named under its bar.
    final slot = room / n;
    expect(
      labels.where((l) => (l.center.dx - slot * (picked + 0.5)).abs() < 1),
      hasLength(1),
    );
  });

  testWidgets('R155-3: a year of months that fit keeps every label', (
    tester,
  ) async {
    await bars(tester, 12, width: 800);
    await tester.pumpAndSettle();
    expect(labelsDrawn(tester), hasLength(12));
  });
}

/// Where the chart's labels are painted, each one's box.
List<Rect> labelsDrawn(WidgetTester tester) {
  final box = tester.renderObject<RenderCustomPaint>(
    find.descendant(
      of: find.byType(PeriodBars),
      matching: find.byType(CustomPaint),
    ),
  );
  final canvas = _Words();
  box.painter!.paint(canvas, box.size);
  return canvas.drawn;
}

/// A canvas that keeps where words are painted on it, and draws nothing.
final class _Words implements Canvas {
  final drawn = <Rect>[];

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) =>
      drawn.add(offset & Size(paragraph.longestLine, paragraph.height));

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
