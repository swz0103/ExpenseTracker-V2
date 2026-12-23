import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// The way to a goal, flown from the lower left to the flag at the upper
/// right: a line as far as [share] of it, dashes for the rest, the goal's
/// icon where they meet. Said in words beside it, so a screen reader
/// passes it by.
class GoalRoute extends StatelessWidget {
  const GoalRoute({
    super.key,
    required this.share,
    required this.color,
    required this.glyph,
  });

  final double share;
  final Color color;
  final Glyph glyph;

  static const _height = 132.0;
  static const _mark = IconTile.medium;

  /// Where [share] of the way is, in a picture of [size]: on a curve that
  /// climbs fast and levels out, its ends a mark in from the edges.
  @visibleForTesting
  static Offset at(double share, Size size) {
    const inset = _mark / 2;
    final from = Offset(inset, size.height - inset);
    final to = Offset(size.width - inset, inset);
    final over = Offset(size.width * 0.38, inset);
    final t = share.clamp(0.0, 1.0);
    return from * ((1 - t) * (1 - t)) + over * (2 * t * (1 - t)) + to * (t * t);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: _height,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = Size(box.maxWidth, _height);
          Widget placed(double share, Widget mark) {
            final point = at(share, size);
            return Positioned(
              left: point.dx - _mark / 2,
              top: point.dy - _mark / 2,
              width: _mark,
              height: _mark,
              child: Center(child: mark),
            );
          }

          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _RoutePainter(
                    share: share,
                    gone: markOf(color),
                    ahead: pastMarkOf(color),
                  ),
                ),
              ),
              if (share < 1)
                placed(
                  1,
                  GlyphIcon(Glyph.flag, size: IconTile.small, color: color),
                ),
              placed(share, SquareIcon(glyph, color, size: _mark)),
            ],
          );
        },
      ),
    ),
  );
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter({
    required this.share,
    required this.gone,
    required this.ahead,
  });

  final double share;

  /// The colour of the way behind, and of the way still to go.
  final Color gone;
  final Color ahead;

  static const _pieces = 48;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _pieces; i++) {
      final behind = i / _pieces < share;
      // Every other step of the way ahead is left out: dashes.
      if (!behind && i.isOdd) continue;
      canvas.drawLine(
        GoalRoute.at(i / _pieces, size),
        GoalRoute.at((i + 1) / _pieces, size),
        line..color = behind ? gone : ahead,
      );
    }
    canvas.drawCircle(GoalRoute.at(0, size), 6, Paint()..color = gone);
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.share != share || old.gone != gone || old.ahead != ahead;
}
