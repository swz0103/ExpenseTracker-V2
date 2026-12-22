import 'package:design/charts/trend_line.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('on a grid the ends are whole steps around every value', () {
    final s = TrendScale.of([1230000, 1480000], step: 50000);
    expect((s.low, s.high), (1200000, 1500000));
    expect(s.grid, [
      1200000,
      1250000,
      1300000,
      1350000,
      1400000,
      1450000,
      1500000,
    ]);
  });

  test('without a grid a tenth of the span is added at each end', () {
    final s = TrendScale.of([100, 200]);
    expect((s.low, s.high), (90, 210));
    expect(s.grid, isEmpty);
  });

  test('a flat line sits in the middle, a negative one too', () {
    final s = TrendScale.of([500, 500]);
    expect(s.yOf(500, 0, 100), 50);
    final debt = TrendScale.of([-120000, -80000], step: 50000);
    expect((debt.low, debt.high), (-150000, -50000));
  });

  test('points sit by their day, the last on the right, higher up', () {
    final painter = TrendPainter(
      points: [
        (day: DateTime.utc(2026, 10, 1), value: 100),
        (day: DateTime.utc(2026, 10, 2), value: 200),
        (day: DateTime.utc(2026, 10, 11), value: 150),
      ],
      color: Palette.green,
    );
    const size = Size(220, 118);
    final plot = painter.plotIn(size);
    final at = painter.placesIn(size);
    expect(at.first.dx, plot.left);
    expect(at.last.dx, plot.right);
    expect(at[1].dx - at[0].dx, closeTo(plot.width / 10, 0.001));
    expect(at[1].dy, lessThan(at[2].dy));
    expect(at[2].dy, lessThan(at[0].dy));
  });

  test('the goal counts toward the scale, so its line is in view', () {
    final painter = TrendPainter(
      points: [(day: DateTime.utc(2026, 10, 1), value: 900000)],
      color: Palette.green,
      step: 50000,
      goal: 1000000,
    );
    expect(painter.scale.high, 1000000);
  });

  test('a line of few days is marked at days from its first to its last, '
      'fewer with large text', () {
    TrendPainter over(int days, {double text = 1}) => TrendPainter(
      points: [
        (day: DateTime.utc(2026, 9, 4), value: 1),
        if (days > 0)
          (day: DateTime.utc(2026, 9, 4).add(Duration(days: days)), value: 2),
      ],
      color: Palette.green,
      textScale: text,
    );
    expect(over(30).markedDays, [
      DateTime.utc(2026, 9, 4),
      DateTime.utc(2026, 9, 14),
      DateTime.utc(2026, 9, 24),
      DateTime.utc(2026, 10, 4),
    ]);
    expect(over(30, text: 2).markedDays, [
      DateTime.utc(2026, 9, 4),
      DateTime.utc(2026, 9, 19),
      DateTime.utc(2026, 10, 4),
    ]);
    expect(over(1).markedDays, hasLength(2));
    expect(over(0).markedDays, hasLength(1));
  });

  test('a line of many months is marked at every second or third, one of '
      'years at its years', () {
    List<DateTime> over(DateTime from, DateTime to) => TrendPainter(
      points: [(day: from, value: 1), (day: to, value: 2)],
      color: Palette.green,
    ).markedMonths;
    expect(over(DateTime.utc(2026, 7, 15), DateTime.utc(2026, 10, 4)), [
      for (final m in [8, 9, 10]) DateTime.utc(2026, m),
    ]);
    // With larger text fewer, so the words stay apart.
    expect(
      TrendPainter(
        points: [
          (day: DateTime.utc(2025, 3, 12), value: 1),
          (day: DateTime.utc(2026, 9, 30), value: 2),
        ],
        color: Palette.green,
        textScale: 1.3,
      ).markedMonths,
      [
        for (final m in [4, 9, 14, 19]) DateTime.utc(2025, m),
      ],
    );
    // 18 months: every third, its January the year.
    expect(over(DateTime.utc(2025, 3, 12), DateTime.utc(2026, 9, 30)), [
      for (final m in [4, 7, 10, 13, 16, 19]) DateTime.utc(2025, m),
    ]);
    expect(over(DateTime.utc(2023, 5, 2), DateTime.utc(2026, 10, 4)), [
      for (final y in [2024, 2025, 2026]) DateTime.utc(y),
    ]);
    expect(over(DateTime.utc(2016, 5, 2), DateTime.utc(2026, 10, 4)), [
      for (final y in [2017, 2019, 2021, 2023, 2025]) DateTime.utc(y),
    ]);
  });

  testWidgets('the chart is one image read as its sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrendLine(
            points: [
              (day: DateTime.utc(2026, 9, 1), value: 1200000),
              (day: DateTime.utc(2026, 10, 1), value: 1250000),
            ],
            color: Palette.green,
            step: 50000,
            spoken: '淨資產走勢，從 120 萬到 125 萬',
          ),
        ),
      ),
    );
    final node = tester.getSemantics(find.byType(TrendLine));
    expect(node.label, '淨資產走勢，從 120 萬到 125 萬');
    expect(node.flagsCollection.isImage, isTrue);
    semantics.dispose();
  });
}
