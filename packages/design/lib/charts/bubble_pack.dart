import 'dart:math';
import 'dart:ui';

/// Where a bubble rests, and how large it is.
typedef BubbleSpot = ({Offset at, double radius});

/// Circles as large as [amounts] (their areas in proportion) packed close
/// into a box [width] across and at most [height] high, none over another
/// and none past its edges, and how high the box is once packed. Each is at
/// least [least] in radius, however little it stands for, and at most
/// [most]; there is [room] over and under them to float in.
({List<BubbleSpot> spots, double height}) packBubbles(
  List<int> amounts, {
  required double width,
  required double height,
  required double least,
  required double most,
  double gap = 5,
  double room = 14,
}) {
  if (amounts.isEmpty) return (spots: const [], height: 0);
  final roots = [for (final a in amounts) sqrt(max(0, a))];
  final largest = roots.reduce(max);
  final box = Size(width, height - 2 * room);
  // Spread sideways by one measure and another: whichever lets them be
  // drawn largest.
  var fit = 0.0;
  var spots = <BubbleSpot>[];
  for (final wide in const [0.8, 1.0, 1.25, 1.5, 1.9, 2.4]) {
    // Packed at any size first, then all drawn to the size that fits; the
    // least radius and the gap in between are asked again at that size, a
    // few times over, as either moves the others.
    var size = 1.0;
    var packed = <BubbleSpot>[];
    for (var round = 0; round < 5; round++) {
      packed = _pack(
        [
          for (final root in roots)
            max(least / size, largest == 0 ? 0.0 : most * root / largest),
        ],
        gap / size,
        wide,
      );
      final bounds = _boundsOf(packed);
      size = min(1, min(box.width / bounds.width, box.height / bounds.height));
    }
    if (size > fit + 0.01) (fit, spots) = (size, packed);
  }
  final bounds = _boundsOf(spots);
  final high = bounds.height * fit + 2 * room;
  final middle = Offset(width / 2, high / 2);
  return (
    spots: [
      for (final spot in spots)
        (
          at: middle + (spot.at - bounds.center) * fit,
          radius: spot.radius * fit,
        ),
    ],
    height: high,
  );
}

Rect _boundsOf(List<BubbleSpot> spots) => [
  for (final spot in spots)
    Rect.fromCircle(center: spot.at, radius: spot.radius),
].reduce((a, b) => a.expandToInclude(b));

/// Each of [radii] put in turn where it touches two of those before it, as
/// near the middle as it goes; sideways counts [wide] times less than up
/// and down, so they spread as the box does.
List<BubbleSpot> _pack(List<double> radii, double gap, double wide) {
  final placed = <BubbleSpot>[(at: Offset.zero, radius: radii.first)];
  for (final radius in radii.skip(1)) {
    Offset? best;
    var nearest = double.infinity;
    void offer(Offset at) {
      final from = Offset(at.dx / wide, at.dy).distance;
      if (from >= nearest) return;
      for (final other in placed) {
        final apart = (at - other.at).distance;
        if (apart < radius + other.radius + gap - 0.01) return;
      }
      nearest = from;
      best = at;
    }

    for (final (i, a) in placed.indexed) {
      // Beside one alone, at the angles of a clock's hours.
      for (var hour = 0; hour < 12; hour++) {
        offer(
          a.at + Offset.fromDirection(hour * pi / 6, a.radius + radius + gap),
        );
      }
      for (final b in placed.skip(i + 1)) {
        _touching(a, b, radius, gap).forEach(offer);
      }
    }
    placed.add((at: best!, radius: radius));
  }
  return placed;
}

/// Where a circle of [radius] touches both [a] and [b].
List<Offset> _touching(BubbleSpot a, BubbleSpot b, double radius, double gap) {
  final fromA = a.radius + radius + gap;
  final fromB = b.radius + radius + gap;
  final line = b.at - a.at;
  final apart = line.distance;
  if (apart > fromA + fromB || apart == 0) return const [];
  final along = (fromA * fromA - fromB * fromB + apart * apart) / (2 * apart);
  final aside = sqrt(max(0, fromA * fromA - along * along));
  final way = line / apart;
  final foot = a.at + way * along;
  final across = Offset(-way.dy, way.dx) * aside;
  return [foot + across, foot - across];
}
