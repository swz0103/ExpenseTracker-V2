import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';

import '../model/words.dart';

/// How far a rate moved over a week: up or down, and how much, in the
/// market's red and green; 持平 when it rounds to nothing. Read out by what
/// it stands on.
class RateMove extends StatelessWidget {
  const RateMove(this.move, {super.key, required this.size, this.color});

  final double move;

  /// How large its figure is.
  final double size;

  /// In place of the market's colours, on a card of its own colour.
  final Color? color;

  /// How wide a [move] is drawn at [size].
  static double widthOf(BuildContext context, double move, double size) {
    final much = RateWords.size(move);
    final words = wordsWidth(
      context,
      much ?? RateWords.flat,
      _style.copyWith(fontSize: size),
    );
    return much == null ? words : words + _side(context, size) * 1.5;
  }

  static const _style = TextStyle(fontWeight: FontWeight.w700);

  /// The triangle's side beside words of [size].
  static double _side(BuildContext context, double size) =>
      size * textGrowth(context) * 0.7;

  @override
  Widget build(BuildContext context) {
    final much = RateWords.size(move);
    final ink = color ?? AppColors.ofMarket(much == null ? 0 : move);
    final words = Text(
      much ?? RateWords.flat,
      maxLines: 1,
      softWrap: false,
      style: _style.copyWith(fontSize: size, color: ink),
    );
    if (much == null) return words;
    final side = _side(context, size);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: Size(side, side * 0.86),
          painter: _Way(up: move > 0, color: ink),
        ),
        SizedBox(width: side / 2),
        words,
      ],
    );
  }
}

/// A small triangle, pointing [up] or down.
class _Way extends CustomPainter {
  const _Way({required this.up, required this.color});

  final bool up;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final (base, point) = up ? (size.height, 0.0) : (0.0, size.height);
    canvas.drawPath(
      Path()
        ..moveTo(0, base)
        ..lineTo(size.width, base)
        ..lineTo(size.width / 2, point)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Way old) => old.up != up || old.color != color;
}
