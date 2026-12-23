import 'package:design/components/colours.dart';
import 'package:design/shape.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// A jar filled to [share] of its height, with [before], last month's
/// share, dashed across it. Said in words beside it, so a screen reader
/// passes it by.
class Jar extends StatelessWidget {
  const Jar({super.key, required this.share, this.before});

  /// 0 to 1.
  final double share;
  final double? before;

  static const _size = Size(124, 148);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: _size,
      painter: JarPainter(
        share: share,
        before: before,
        dark: Shade.dark,
        contrast: Shade.contrast,
      ),
    ),
  );
}

/// Draws a [Jar].
@visibleForTesting
class JarPainter extends CustomPainter {
  const JarPainter({
    required this.share,
    required this.before,
    required this.dark,
    required this.contrast,
  });

  final double share;
  final double? before;

  /// The theme it was drawn in: drawn again when it changes.
  final bool dark;
  final bool contrast;

  static const _lid = 14.0;
  static const _neck = 10.0;
  static const _glass = 2.5;
  static const _dash = 5.0;
  static const _gap = 4.0;

  /// Where the line of [share] is, from the top of a jar [height] tall:
  /// the body under the neck holds it, from the bottom up.
  static double levelAt(double share, double height) {
    const top = _lid + _neck + _glass;
    final bottom = height - _glass;
    return bottom - (bottom - top) * share.clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        _glass,
        _lid + _neck,
        size.width - _glass,
        size.height - _glass / 2,
      ),
      const Radius.circular(Radii.extraLarge),
    );
    const inset = 18.0;
    canvas.drawRRect(body, Paint()..color = trackOf(Palette.green, 0.12));
    canvas.save();
    canvas.clipRRect(body);
    canvas.drawRect(
      Rect.fromLTRB(0, levelAt(share, size.height), size.width, size.height),
      Paint()..color = markOf(Palette.green),
    );
    canvas.restore();
    final glass = Paint()
      ..color = AppColors.muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = _glass;
    canvas.drawRRect(body, glass);
    // The lid, and the neck down to the body.
    canvas.drawRRect(
      RRect.fromLTRBR(
        inset,
        _glass / 2,
        size.width - inset,
        _lid,
        const Radius.circular(Radii.extraSmall),
      ),
      Paint()..color = AppColors.muted,
    );
    for (final x in [inset + _glass * 2, size.width - inset - _glass * 2]) {
      canvas.drawLine(Offset(x, _lid), Offset(x, _lid + _neck), glass);
    }
    if (before case final before?) {
      final y = levelAt(before, size.height);
      // Ink, which shows on the glass and on what fills it.
      final line = Paint()
        ..color = AppColors.ink
        ..strokeWidth = 1.5;
      for (var x = _glass * 2; x < size.width - _glass * 2; x += _dash + _gap) {
        final end = (x + _dash).clamp(0.0, size.width - _glass * 2);
        canvas.drawLine(Offset(x, y), Offset(end, y), line);
      }
    }
  }

  @override
  bool shouldRepaint(JarPainter old) =>
      old.share != share ||
      old.before != before ||
      old.dark != dark ||
      old.contrast != contrast;
}
