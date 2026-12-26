import 'package:design/places/flag_mark.dart';
import 'package:design/places/scene_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drawn.dart';
import '../support/scenes.dart';

void main() {
  test('every currency with a flag has a place, and the other way round', () {
    expect(SceneView.codes.toSet(), FlagMark.codes.toSet());
  });

  test('no two places are alike', () async {
    final places = {for (final code in SceneView.codes) code: await card(code)};
    for (final MapEntry(key: code, value: one) in places.entries) {
      for (final MapEntry(key: other, value: two) in places.entries) {
        if (code.compareTo(other) >= 0) continue;
        expect(one.apartFrom(two), greaterThan(0.05), reason: '$code, $other');
      }
    }
  });

  test('a place there is no picture of is its sky alone', () async {
    final sky = await card('XXX');
    for (final y in const [0, 40, 85]) {
      expect(near(sky.pixel(0, y), sky.pixel(109, y)), isTrue);
    }
    expect(near(sky.pixel(0, 0), SceneColors.plain.above), isTrue);
    expect(near(sky.pixel(0, 85), SceneColors.plain.below), isTrue);
  });

  test('the chosen one is the same picture at dusk', () async {
    final dusk = await card('JPY', chosen: true);
    expect(near(dusk.pixel(0, 0), SceneColors.chosen.above), isTrue);
    expect(near(dusk.pixel(2, 84), SceneColors.chosen.near), isTrue);
  });

  testWidgets('what is written on it stands on it, on a card of any size', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 110,
            height: 86,
            child: SceneView('JPY', child: Text('日圓')),
          ),
        ),
      ),
    );
    expect(find.text('日圓'), findsOneWidget);
    expect(tester.getSize(find.byType(SceneView)), const Size(110, 86));
    // With no room at all, nothing to paint, and nothing breaks.
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: SceneView('JPY'))),
    );
    expect(tester.takeException(), isNull);
  });

  test('it is painted again for another place, light or width', () {
    const painter = ScenePainter('JPY', chosen: false, wide: false);
    bool again(String code, {bool chosen = false, bool wide = false}) =>
        painter.shouldRepaint(ScenePainter(code, chosen: chosen, wide: wide));
    expect(again('JPY'), isFalse);
    expect(again('KRW'), isTrue);
    expect(again('JPY', chosen: true), isTrue);
    expect(again('JPY', wide: true), isTrue);
  });
}
