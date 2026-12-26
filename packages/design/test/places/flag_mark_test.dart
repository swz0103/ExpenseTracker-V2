import 'package:design/places/flag_mark.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drawn.dart';

void main() {
  testWidgets('a flag is a circle of its size, and nothing to read out', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: FlagMark('JPY', size: 32))),
    );
    expect(tester.getSize(find.byType(FlagMark)), const Size.square(32));
    expect(find.byType(ClipOval), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FlagMark),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
  });

  test('a currency there is no flag of is a plain round', () async {
    final none = await drawn(
      20,
      20,
      (canvas) => const FlagPainter('XXX').paint(canvas, const Size.square(20)),
    );
    expect(FlagMark.codes, isNot(contains('XXX')));
    for (final (x, y) in const [(0.0, 0.0), (0.5, 0.5), (1.0, 1.0)]) {
      expect(near(none.at(x, y), AppColors.muted), isTrue);
    }
  });

  test('it is painted again only for another country', () {
    const flag = FlagPainter('JPY');
    expect(flag.shouldRepaint(const FlagPainter('JPY')), isFalse);
    expect(flag.shouldRepaint(const FlagPainter('KRW')), isTrue);
  });
}
