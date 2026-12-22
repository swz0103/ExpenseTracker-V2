import 'package:flutter/material.dart';

import '../glyphs.dart';
import '../haptics.dart';
import '../shape.dart';
import '../sizes.dart';
import '../spacing.dart';
import '../theme.dart';
import 'one_line.dart';

/// A wide button drawn as the place of what is not there yet: a dashed
/// outline with no fill, ＋ and what a tap adds, such as ＋幫某人付錢 at the
/// end of the people. The dashes tell it from the cards above it, which
/// are things to open.
class DashedButton extends StatelessWidget {
  const DashedButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  static const _radius = Radii.large;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: CustomPaint(
        foregroundPainter: const _Dashes(),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(_radius),
            onTap: () {
              Haptics.selection();
              onTap();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Controls.row),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.s4,
                  vertical: Space.s2,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const GlyphIcon(
                      Glyph.add,
                      size: 18,
                      color: AppColors.accent,
                      tinted: false,
                    ),
                    const SizedBox(width: Space.s2),
                    Flexible(
                      child: OneLine(
                        label,
                        style: const TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The outline of a [DashedButton], in the colour of what waits to be
/// filled in.
class _Dashes extends CustomPainter {
  const _Dashes();

  static const _dash = 5.0;
  static const _gap = 4.0;
  static const _width = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(_width / 2),
          const Radius.circular(DashedButton._radius),
        ),
      );
    final paint = Paint()
      ..color = AppColors.faint
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width;
    for (final side in outline.computeMetrics()) {
      // As many whole dashes as go round, each gap stretched to suit, so
      // the last does not run into the first.
      final count = (side.length / (_dash + _gap)).floor();
      if (count == 0) continue;
      final step = side.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(side.extractPath(i * step, i * step + _dash), paint);
      }
    }
  }

  // Its colours change with the theme, which builds every page anew.
  @override
  bool shouldRepaint(_Dashes old) => true;
}
