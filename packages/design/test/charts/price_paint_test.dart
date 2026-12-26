import 'dart:ui' as ui;

import 'package:design/charts/price_paint.dart';
import 'package:design/charts/trend_line.dart' show TrendPoint;
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the prices beside the line', () {
    for (final (what, values, prices) in [
      ('of hundreds', [51000, 105000], [40000, 60000, 80000, 100000, 120000]),
      ('of cents', [1005, 1012], [1004, 1006, 1008, 1010, 1012, 1014]),
      ('that never moved', [50000, 50000], [49000, 50000, 51000]),
      ('of a penny', [1, 1], [0, 1, 2]),
    ]) {
      test(what, () {
        final scale = PriceScale.of(values);
        expect(scale.prices, prices);
        for (final value in values) {
          expect(value, inInclusiveRange(scale.low, scale.high));
        }
      });
    }

    test('are few and whole steps, whatever the prices', () {
      for (var low = 7; low < 4000000; low = low * 3 + 11) {
        for (final times in [1.01, 1.4, 3.0, 20.0]) {
          final scale = PriceScale.of([low, (low * times).ceil()]);
          expect(scale.prices.length, inInclusiveRange(3, 8), reason: '$low');
          expect(scale.prices.last, scale.high, reason: '$low $times');
        }
      }
    });
  });

  PriceLinePainter line({
    List<TrendPoint>? points,
    PriceGuide? guide = const (value: 50300, words: '均價 503'),
    Set<int> buys = const {3},
    Color color = AppColors.rise,
    double beside = 50,
    double growth = 1,
  }) => PriceLinePainter(
    points: points ?? _points,
    written: _written,
    guide: guide,
    buys: buys,
    color: color,
    beside: beside,
    growth: growth,
  );

  test('the line stays inside its plot, the prices to its right', () {
    const size = Size(320, 208);
    final painter = line();
    final plot = painter.plotIn(size);
    expect(plot.right, 270);
    for (final at in painter.placesIn(size)) {
      expect(plot.contains(at), isTrue);
    }
    // One day alone is drawn too.
    expect(line(points: [_points.first]).placesIn(size), hasLength(1));
  });

  testWidgets('it draws, with and without an average and buys', (tester) async {
    for (final painter in [
      line(),
      line(guide: null, buys: const {}),
      line(growth: 2, beside: 90),
      line(points: const [], buys: const {}),
    ]) {
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(320, 208));
      recorder.endRecording().dispose();
      expect(tester.takeException(), isNull);
    }
  });

  test('it is drawn again only for something else', () {
    expect(line().shouldRepaint(line(buys: {3})), isFalse);
    for (final other in [
      line(points: [..._points]),
      line(guide: null),
      line(buys: {4}),
      line(color: AppColors.fall),
      line(beside: 60),
      line(growth: 1.5),
    ]) {
      expect(line().shouldRepaint(other), isTrue);
    }
  });
}

String _written(int price, {int? step}) => '${price / 100}';

final _points = [
  for (var i = 0; i < 10; i++)
    (day: DateTime.utc(2026, 10, 1 + i), value: 50000 + 100 * i),
];
