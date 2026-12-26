import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/src/feature/rate_move.dart';

import '../support/screen.dart';

void main() {
  Color? inkOf(WidgetTester tester, String words) =>
      tester.widget<Text>(find.text(words)).style?.color;
  final mark = find.descendant(
    of: find.byType(RateMove),
    matching: find.byType(CustomPaint),
  );

  testWidgets('up is red, down green, and nothing much 持平', (tester) async {
    await onCard(tester, const RateMove(0.012, size: 10));
    expect(inkOf(tester, '1.2%'), AppColors.rise);
    expect(mark, findsOneWidget);
    await onCard(tester, const RateMove(-0.012, size: 10));
    expect(inkOf(tester, '1.2%'), AppColors.fall);
    await onCard(tester, const RateMove(0.0002, size: 10));
    expect(inkOf(tester, '持平'), AppColors.muted);
    expect(mark, findsNothing);
  });

  testWidgets('how wide it is, is known before it is drawn', (tester) async {
    for (final move in [0.012, -0.123, 0.0]) {
      late double wide;
      await onCard(
        tester,
        Row(
          children: [
            Builder(
              builder: (context) {
                wide = RateMove.widthOf(context, move, 10);
                return RateMove(move, size: 10);
              },
            ),
          ],
        ),
        scale: 1.3,
      );
      expect(tester.getSize(find.byType(RateMove)).width, closeTo(wide, 0.5));
    }
  });

  testWidgets('on a card of its own colour it is in the ink given, and its '
      'mark points the way it went', (tester) async {
    const ink = Color(0xFF123456);
    await onCard(tester, const RateMove(0.01, size: 10, color: ink));
    expect(inkOf(tester, '1.0%'), ink);
    final size = tester.getSize(mark);
    final wide = Offset(size.width * 0.15, size.height * 0.2);
    expect(mark, paints..path(excludes: [wide], color: ink));
    await onCard(tester, const RateMove(-0.01, size: 10, color: ink));
    expect(mark, paints..path(includes: [wide], color: ink));
  });
}
