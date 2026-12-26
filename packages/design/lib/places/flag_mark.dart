import 'package:flutter/widgets.dart';

import '../theme.dart';
import 'flag_art.dart';
import 'flag_brush.dart';
import 'place_colors.dart';

/// The flag of the country whose currency is [code], in a circle of
/// [size]: a plain round of the muted grey for one there is no flag of.
/// Read by no screen reader: its country or currency stands beside it.
class FlagMark extends StatelessWidget {
  const FlagMark(this.code, {super.key, required this.size});

  final String code;
  final double size;

  /// The currencies there is a flag of.
  static Iterable<String> get codes => flagArt.keys;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: FlagColors.edge),
      ),
      child: ClipOval(child: CustomPaint(painter: FlagPainter(code))),
    ),
  );
}

/// What [FlagMark] paints, over the whole of a square.
class FlagPainter extends CustomPainter {
  const FlagPainter(this.code);

  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width, size.height);
    final brush = FlagBrush(canvas);
    final draw = flagArt[code];
    draw == null ? brush.ground(AppColors.muted) : draw(brush);
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlagPainter old) => old.code != code;
}
