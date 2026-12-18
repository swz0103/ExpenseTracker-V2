import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/feature/donut.dart';

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);
const _green = Color(0xFF00FF00);

/// A canvas that keeps each arc drawn: where it starts, how far it
/// sweeps and its colour.
class _Arcs implements Canvas {
  final arcs = <(double, double, Color)>[];

  @override
  void drawArc(Rect rect, double start, double sweep, bool center, Paint p) =>
      arcs.add((start, sweep, p.color));

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

List<(double, double, Color)> _drawn(WidgetTester tester) {
  final canvas = _Arcs();
  final paint = tester.widget<CustomPaint>(
    find.descendant(of: find.byType(Donut), matching: find.byType(CustomPaint)),
  );
  paint.painter!.paint(canvas, const Size(80, 80));
  return canvas.arcs;
}

Future<void> _show(WidgetTester tester, List<(int, Color)> slices) =>
    tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: Donut(slices: slices, size: 80, center: const Text('4')),
        ),
      ),
    );

void main() {
  testWidgets('each slice its share of the ring, clockwise from the top, '
      'the centre in the hole', (tester) async {
    await _show(tester, const [(3, _red), (0, _green), (1, _blue)]);
    expect(find.text('4'), findsOneWidget);
    final arcs = _drawn(tester);
    // Nothing for a slice of nothing; 3 of 4 and 1 of 4, a thin gap
    // between them.
    expect(arcs.map((a) => a.$3), [_red, _blue]);
    const gap = 0.035;
    expect(arcs[0].$1, closeTo(-pi / 2 + gap / 2, 1e-9));
    expect(arcs[0].$2, closeTo(2 * pi * 3 / 4 - gap, 1e-9));
    expect(arcs[1].$1, closeTo(-pi / 2 + 2 * pi * 3 / 4 + gap / 2, 1e-9));
    expect(arcs[1].$2, closeTo(2 * pi / 4 - gap, 1e-9));
  });

  testWidgets('one slice is the whole ring; nothing at all is a bare track', (
    tester,
  ) async {
    await _show(tester, const [(5, _red)]);
    expect(_drawn(tester).single.$2, closeTo(2 * pi, 1e-9));
    await _show(tester, const [(0, _red), (-2, _blue)]);
    final bare = _drawn(tester).single;
    expect((bare.$2, bare.$3 == _red), (2 * pi, false));
  });
}
