import 'dart:math';

import 'package:flutter/material.dart';

import '../controls.dart';
import '../motion.dart';
import 'bubble_pack.dart';

/// One bubble of a [BubbleChart]: as large as [amount], known by [id] from
/// one build to the next, read out as [label] with [spoken] after it.
final class Bubble {
  const Bubble({
    required this.id,
    required this.amount,
    required this.label,
    required this.spoken,
    required this.build,
    this.onTap,
  });

  final Object id;
  final int amount;
  final String label;
  final String spoken;

  /// What is drawn in it, given its radius.
  final Widget Function(double radius) build;
  final VoidCallback? onTap;
}

/// Shares of a whole as bubbles, the larger the more (2026-12-25). They move
/// only a little, for a chart is there to be read: they come up softly one
/// after another, sway a hair's breadth for a few seconds and then stand
/// still, and one tapped gives a little. With other [bubbles], such as
/// another month's, those that stay glide to their new places and sizes.
/// While the phone asks for less motion they stand still from the first.
class BubbleChart extends StatefulWidget {
  const BubbleChart({
    super.key,
    required this.bubbles,
    this.least = 25,
    this.shape = 0.86,
  });

  final List<Bubble> bubbles;

  /// The radius of the smallest, which still holds a mark and a share.
  final double least;

  /// How high the box is at most, of how wide it is.
  final double shape;

  @override
  State<BubbleChart> createState() => _BubbleChartState();
}

class _BubbleChartState extends State<BubbleChart>
    with TickerProviderStateMixin {
  /// The coming up and the sway after it, run once each time the bubbles
  /// change; at its end all are at their places.
  // Exception to motion: set at its end instead while motion is off.
  late final _sway = AnimationController(vsync: this, duration: _swayTime);

  /// The give of the one tapped, [_pressed].
  late final _give = AnimationController(vsync: this);
  int? _pressed;

  static const _swayTime = Duration(seconds: 5);

  ({List<BubbleSpot> spots, double height})? _packed;

  /// Where those that were here before come from; null for a new one, which
  /// comes up where it is.
  List<BubbleSpot?> _from = const [];

  /// What [_packed] was packed for: the width and each bubble's amount.
  (double, List<(Object, int)>)? _packedFor;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void dispose() {
    _sway.dispose();
    _give.dispose();
    super.dispose();
  }

  /// The bubbles packed [width] across, again only when it or they changed.
  ({List<BubbleSpot> spots, double height}) _packedIn(double width) {
    final amounts = [for (final b in widget.bubbles) (b.id, b.amount)];
    final before = _packedFor;
    final old = _packed;
    if (old != null &&
        before != null &&
        before.$1 == width &&
        _same(before.$2, amounts)) {
      return old;
    }
    final packed = packBubbles(
      [for (final b in widget.bubbles) b.amount],
      width: width,
      height: width * widget.shape,
      least: widget.least,
      most: width * 0.27,
    );
    final were = {
      if (old != null && before != null)
        for (final (i, b) in before.$2.indexed) b.$1: old.spots[i],
    };
    _from = [for (final b in widget.bubbles) were[b.id]];
    _pressed = null;
    _packedFor = (width, amounts);
    _packed = packed;
    if (_still) {
      _sway.value = 1;
    } else {
      // From the next frame on: this build draws them as they start.
      _sway
        ..value = 0
        ..forward();
    }
    return packed;
  }

  static bool _same(List<(Object, int)> a, List<(Object, int)> b) =>
      a.length == b.length && a.indexed.every((at) => at.$2 == b[at.$1]);

  void _press(int i) {
    final onTap = widget.bubbles[i].onTap;
    if (onTap == null) return;
    _pressed = i;
    _give
      ..duration = Motion.of(context, Motion.medium4)
      ..forward(from: 0);
    onTap();
  }

  /// The one at [point]; none beside them all.
  int? _hit(Offset point) {
    final at = _packed!.spots.indexWhere(
      (spot) => (point - spot.at).distance <= spot.radius,
    );
    return at < 0 ? null : at;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final packed = _packedIn(constraints.maxWidth);
      return SizedBox(
        height: packed.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                excludeFromSemantics: true,
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  if (_hit(details.localPosition) case final i?) _press(i);
                },
                child: ExcludeSemantics(child: _drawn(packed.spots)),
              ),
            ),
            // What a screen reader finds, where each bubble rests.
            for (final (i, spot) in packed.spots.indexed)
              Positioned.fromRect(
                rect: Rect.fromCircle(center: spot.at, radius: spot.radius),
                child: _read(widget.bubbles[i]),
              ),
          ],
        ),
      );
    },
  );

  /// Read, but not touched: a finger goes through to the bubbles.
  Widget _read(Bubble bubble) => bubble.onTap == null
      ? Semantics(
          label: bubble.label,
          value: bubble.spoken,
          child: const SizedBox.expand(),
        )
      : ReadAsButton(
          label: bubble.label,
          value: bubble.spoken,
          onTap: bubble.onTap,
          child: const SizedBox.expand(),
        );

  Widget _drawn(List<BubbleSpot> spots) => Flow(
    delegate: _BubbleFlow(this, spots, _from),
    clipBehavior: Clip.none,
    children: [
      for (final (i, bubble) in widget.bubbles.indexed)
        RepaintBoundary(
          key: ValueKey(bubble.id),
          child: bubble.build(spots[i].radius),
        ),
    ],
  );
}

/// Draws each bubble where it is now, by moving what is drawn already: a
/// frame builds and lays out nothing.
class _BubbleFlow extends FlowDelegate {
  _BubbleFlow(this.chart, this.spots, this.from)
    : super(repaint: Listenable.merge([chart._sway, chart._give]));

  final _BubbleChartState chart;
  final List<BubbleSpot> spots;
  final List<BubbleSpot?> from;

  /// How far a bubble sways, in logical pixels: under half the gap between
  /// two, so they never touch.
  static const _reach = 2.0;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tight(Size.fromRadius(spots[i].radius));

  @override
  void paintChildren(FlowPaintingContext context) {
    final done = chart._sway.value;
    final time = done * _BubbleChartState._swayTime.inMilliseconds;
    for (var i = 0; i < context.childCount; i++) {
      final spot = spots[i];
      final was = from[i];
      // Each a little after the one before it.
      final came = Curves.easeOutCubic.transform(
        done == 1
            ? 1
            : ((time - 45 * i) / Motion.long2.inMilliseconds).clamp(0, 1),
      );
      if (came == 0 && was == null) continue;
      var at = was == null
          ? spot.at + Offset(0, 10 * (1 - came))
          : Offset.lerp(was.at, spot.at, came)!;
      var scale = was == null
          ? 0.86 + 0.14 * came
          : 1 + (was.radius / spot.radius - 1) * (1 - came);
      // Out of step with one another, and less and less.
      final turn = time / 1000;
      at +=
          Offset(sin(turn * 1.5 + i * 2.1), cos(turn * 1.2 + i * 1.3)) *
          (_reach * came * (1 - done));
      if (i == chart._pressed) scale *= 1 - 0.06 * _givenAt(chart._give.value);
      final corner = at - Offset(spot.radius, spot.radius) * scale;
      context.paintChild(
        i,
        opacity: was == null ? came : 1,
        transform: Matrix4.identity()
          ..translateByDouble(corner.dx, corner.dy, 0, 1)
          ..scaleByDouble(scale, scale, 1, 1),
      );
    }
  }

  /// In quickly, back slowly.
  static double _givenAt(double t) => t < 0.3
      ? Curves.easeOut.transform(t / 0.3)
      : 1 - Curves.easeInOut.transform((t - 0.3) / 0.7);

  @override
  bool shouldRelayout(_BubbleFlow old) => old.spots != spots;

  @override
  bool shouldRepaint(_BubbleFlow old) => old.spots != spots || old.from != from;
}
