import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/src/feature/goal_route.dart';

import '../support/screen.dart';

void main() {
  const size = Size(300, 132);

  test('the way climbs from the lower left to the upper right', () {
    final way = [for (var i = 0; i <= 10; i++) GoalRoute.at(i / 10, size)];
    for (var i = 1; i < way.length; i++) {
      expect(way[i].dx, greaterThan(way[i - 1].dx));
      expect(way[i].dy, lessThan(way[i - 1].dy));
    }
    expect(GoalRoute.at(3, size), way.last);
    expect(GoalRoute.at(-1, size), way.first);
    expect((Offset.zero & size).contains(way.first), isTrue);
    expect((Offset.zero & size).contains(way.last), isTrue);
  });

  testWidgets('a flag at the end until it is there', (tester) async {
    Finder flag() =>
        find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.flag);
    Future<void> show(double share) => onScreen(
      tester,
      Center(
        child: GoalRoute(share: share, color: Colors.teal, glyph: Glyph.plane),
      ),
    );
    await show(0.4);
    expect(flag(), findsOneWidget);
    await show(1);
    expect(flag(), findsNothing);
  });
}
