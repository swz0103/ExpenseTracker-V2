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
    required Glyph this.glyph,
    required this.color,
    required String this.title,
    this.detail,
    required Widget this.amount,
    this.onTap,
    this.onLongPress,
    this.above = false,
    this.below = false,
    this.merge = true,
    this.tint = 0.16,
    this.picked,
    this.actions,
  }) : leading = null,
       body = null;

  /// A row whose mark and words are drawn by the page: [leading] on the
  /// line (a letter or an icon), [body] the words beside [amount], or all
  /// the row says when that is null.
  const TimelineRecord.custom({
    super.key,
    required Widget this.leading,
    required this.color,
    required Widget this.body,
    this.amount,
    this.onTap,
    this.onLongPress,
    this.above = false,
    this.below = false,
    this.merge = true,
    this.tint = 0.16,
    this.picked,
    this.actions,
  }) : glyph = null,
       title = null,
       detail = null;

  final Glyph? glyph;
  final Widget? leading;
  final Widget? body;

  /// The category's colour: the icon's and, tinted, the card's.
  final Color color;
  final String? title;
  final String? detail;

  /// The amount, usually an `AmountText` in the colour of its direction.
  final Widget? amount;
  final VoidCallback? onTap;

  /// Opens the row's quick menu; every choice there has a button
  /// elsewhere too.
  final VoidCallback? onLongPress;

  /// Whether the line goes on up to the row before, and down to the next.
  final bool above;
  final bool below;

  /// Whether the row is one node to a screen reader by itself; off when
  /// what holds it merges it with more, such as the actions a slide opens.
  final bool merge;

  /// How much of [color] is in the card's tint: more for the one row to
  /// act on now.
  final double tint;

  /// Whether the row is one of those picked, while rows are being picked:
  /// a mark in place of its own and a line around its card, and said to a
  /// screen reader. Null while none are.
  final bool? picked;

  /// Buttons in the card under the words and the amount, such as 略過 and
  /// 入帳. Each is read and pressed on its own, so a row with them is not
  /// merged, whatever [merge] says.
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final words =
        body ??
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            OneLine(
              title!,
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail case final detail?) OneLine(detail, style: mutedSmall),
          ],
        );
    final line = Row(
      children: [
        Expanded(child: words),
        if (amount case final amount?) ...[
          const SizedBox(width: Space.s2),
          amount,
        ],
      ],
    );
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: IconTile.row,
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _Line(above: above, below: below),
                child: Center(
                  child: picked ?? false
                      ? const RoundIcon(
                          Glyph.check,
                          AppColors.accent,
                          size: IconTile.small,
                          filled: true,
                        )
                      : leading ??
                            RoundIcon(glyph!, color, size: IconTile.small),
                ),
              ),
            ),
          ),
          const SizedBox(width: Space.s2),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s1),
              child: _card(line),
            ),
          ),
        ],
      ),
    );
    final said = picked == null ? row : Semantics(selected: picked, child: row);
    return merge && actions == null ? MergeSemantics(child: said) : said;
  }

  /// The card in the tint, holding [line] and any [actions] under it.
  Widget _card(Widget line) {
    final radius = BorderRadius.circular(Radii.large);
    return Material(
      color: tintOf(color, tint),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: picked ?? false
            ? const BorderSide(color: AppColors.accent, width: 2)
            : BorderSide.none,
      ),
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
            child: actions == null
                ? line
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      line,
                      const SizedBox(height: Space.s2),
                      actions!,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// A point on the line down a list of [TimelineRecord]s with no card of
/// its own, such as 今天 above what is still to come: a dot in [color]
/// and [label] beside it.
class TimelinePoint extends StatelessWidget {
  const TimelinePoint(
    this.label, {
    super.key,
    this.color = AppColors.accent,
    this.above = false,
    this.below = false,
  });

  final String label;
  final Color color;

  /// Whether the line goes on up to the row before, and down to the next.
  final bool above;
  final bool below;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: IconTile.row,
          child: CustomPaint(
            painter: _Line(above: above, below: below),
            child: Center(
              child: Container(
                width: Space.s3,
                height: Space.s3,
                decoration: BoxDecoration(
                  color: markOf(color),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.s2),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s2),
            child: Text(
              label,
              style: TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w800,
                color: deepOf(color),
              ),
            ),
          ),
        ),
      ],
    ),
  );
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
