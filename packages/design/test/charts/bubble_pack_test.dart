import 'dart:ui';

import 'package:design/charts/bubble_pack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const box = Size(328, 256);

  bool inside(Offset at, double radius, {double slack = 0.01}) =>
      at.dx - radius >= -slack &&
      at.dy - radius >= -slack &&
      at.dx + radius <= box.width + slack &&
      at.dy + radius <= box.height + slack;

  ({List<BubbleSpot> spots, double height}) packed(List<int> amounts) =>
      packBubbles(
        amounts,
        width: box.width,
        height: box.height,
        least: 25,
        most: 88,
      );
  List<BubbleSpot> pack(List<int> amounts) => packed(amounts).spots;

  group('packed', () {
    for (final amounts in [
      [100],
      [100, 90],
      [900000, 10, 10, 10, 10, 10, 10, 20],
      [40, 30, 20, 15, 10, 8, 5, 12],
      [10, 10, 10, 10, 10, 10, 10, 10],
      [0, 0],
    ]) {
      test('$amounts: inside the box, apart, none too small', () {
        final spots = pack(amounts);
        expect(spots, hasLength(amounts.length));
        for (final (i, a) in spots.indexed) {
          expect(inside(a.at, a.radius), isTrue, reason: '$i $a');
          expect(a.radius, greaterThan(22), reason: '$i');
          for (final b in spots.skip(i + 1)) {
            expect(
              (a.at - b.at).distance,
              greaterThan(a.radius + b.radius),
              reason: '$i',
            );
          }
        }
      });
    }

    test('nothing to pack', () => expect(pack(const []), isEmpty));

    test('the box is no higher than they need', () {
      final one = packed([100]);
      expect(one.height, closeTo(2 * 88 + 28, 0.01));
      expect(one.spots.single.at.dy, one.height / 2);
      expect(packed([9, 8, 7, 6, 5, 4]).height, lessThanOrEqualTo(box.height));
    });

    test('areas are in proportion to the amounts', () {
      final spots = pack([400, 100]);
      expect(spots[0].radius / spots[1].radius, closeTo(2, 0.01));
    });
  });
}
