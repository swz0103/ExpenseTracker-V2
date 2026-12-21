import 'package:flutter/material.dart';

import '../glyphs.dart';
import '../shape.dart';
import '../sizes.dart';
import '../spacing.dart';
import '../theme.dart';
import 'colours.dart';
import 'marks.dart';
import 'one_line.dart';

/// One record in a list, as 首頁, 紀錄, an account and a card list them
/// (2026-12-20): its category's round icon on a line down the left, then
/// a card in the category's tint with [title] and, under it, [detail]
/// (帳戶, or 名稱 · 帳戶), and [amount] on the right.
///
/// The whole row is one thing to a screen reader, read in one go: the
/// title, the detail and the amount as its own words say it (an
/// `AmountText` reads 支出 180 元). [above] and [below] draw the line on
/// to the row before and after, so rows of a day read as one timeline.
class TimelineRecord extends StatelessWidget {
  const TimelineRecord({
    super.key,
    required this.glyph,
    required this.color,
    required this.title,
    this.detail,
    required this.amount,
    this.onTap,
    this.onLongPress,
    this.above = false,
    this.below = false,
  });

  final Glyph glyph;

  /// The category's colour: the icon's and, tinted, the card's.
  final Color color;
  final String title;
  final String? detail;

  /// The amount, usually an `AmountText` in the colour of its direction.
  final Widget amount;
  final VoidCallback? onTap;

  /// Opens the row's quick menu (H2); every choice there has a button
  /// elsewhere too.
  final VoidCallback? onLongPress;

  /// Whether the line goes on up to the row before, and down to the next.
  final bool above;
  final bool below;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        OneLine(
          title,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (detail case final detail?) OneLine(detail, style: mutedSmall),
      ],
    );
    final card = Material(
      color: tintOf(color, 0.16),
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Controls.tall),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s3,
              vertical: Space.s2,
            ),
            child: Row(
              children: [
                Expanded(child: words),
                const SizedBox(width: Space.s2),
                amount,
              ],
            ),
          ),
        ),
      ),
    );
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: IconTile.row,
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _Line(above: above, below: below),
                  child: Center(
                    child: RoundIcon(glyph, color, size: IconTile.small),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.s2),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s1),
                child: card,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The line down the icons: up to the row before when [above], down to
/// the next when [below], in the colour of thin rules.
class _Line extends CustomPainter {
  _Line({required this.above, required this.below});

  final bool above;
  final bool below;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final mid = size.height / 2;
    final paint = Paint()
      ..color = AppColors.line
      ..strokeWidth = 2;
    if (above) canvas.drawLine(Offset(x, 0), Offset(x, mid), paint);
    if (below) canvas.drawLine(Offset(x, mid), Offset(x, size.height), paint);
  }

  @override
  bool shouldRepaint(_Line old) => old.above != above || old.below != below;
}
