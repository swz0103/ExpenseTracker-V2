import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../model/words.dart';
import 'recurring_looks.dart';

/// An item as one row in its colour: mark, name over how often and from
/// where, the amount over a small tag with the next date (or [lines] in
/// place of the second line, and [trailing] after it all).
class RecurringRow extends StatelessWidget {
  const RecurringRow({
    super.key,
    required this.scope,
    required this.item,
    required this.onTap,
    this.grey = false,
    this.trailing,
    this.lines,
    this.spokenLines,
  });

  final RecurringScope scope;
  final Recurring item;
  final VoidCallback onTap;
  final bool grey;
  final Widget? trailing;
  final List<String>? lines;

  /// [lines] as a screen reader says them: each amount in words, and
  /// 金額已隱藏 rather than dots while amounts are hidden.
  final List<String>? spokenLines;

  @override
  Widget build(BuildContext context) {
    final (glyph, mark) = scope.markOf(item);
    final color = grey ? AppColors.faint : mark;
    final next = grey || lines != null
        ? ''
        : switch (scope.book.nextDate(item)) {
            final d? => formatDay(d, today: scope.today),
            null => '',
          };
    final sub =
        lines?.join(' · ') ??
        '${rhythmOf(item)} · ${scope.book.accountOf(item.account).name}';
    // With large text the amount goes under the words: beside them, with
    // a switch at the end, it leaves a day such as 3/15 no room on a small
    // phone (review 128).
    final whole = largeText(context);
    return ColorCard(
      color: color,
      amount: 0.16,
      radius: Radii.large,
      onTap: onTap,
      label: RecurringWords.rowLabel(
        item.name,
        spokenLines?.join(' · ') ?? sub,
        next,
      ),
      spoken: scope.spokenOf(item),
      padding: const EdgeInsets.fromLTRB(
        Space.s2,
        Space.s2,
        Space.s3,
        Space.s2,
      ),
      child: Row(
        children: [
          _mark(glyph, color),
          const SizedBox(width: Space.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WholeText(
                  item.name,
                  style: TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w800,
                    color: deepOf(color),
                  ),
                ),
                WholeText(sub, style: mutedCaption),
                if (whole) ...[
                  const SizedBox(height: Space.half),
                  _amountAndNext(color, next, start: true),
                ],
              ],
            ),
          ),
          if (!whole) ...[
            const SizedBox(width: Space.s2),
            _amountAndNext(color, next),
          ],
          if (trailing case final t?) ...[const SizedBox(width: Space.s2), t],
        ],
      ),
    );
  }

  /// The item's [glyph] in [color], or on white in grey when paused.
  Widget _mark(Glyph glyph, Color color) => grey
      ? Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(Radii.medium),
          ),
          alignment: Alignment.center,
          child: GlyphIcon(glyph, size: 20, color: AppColors.muted),
        )
      : SquareIcon(glyph, color, size: IconTile.row);

  /// The amount, over a tag in [color] with the [next] date when there is
  /// one; at the [start] of its room under the words, else at its end.
  Widget _amountAndNext(Color color, String next, {bool start = false}) =>
      Column(
        crossAxisAlignment: start
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Text(
            '${item.income ? '+' : ''}${scope.amountOf(item)}',
            semanticsLabel: scope.spokenOf(item),
            style: TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w800,
              color: item.income && !grey ? AppColors.positive : AppColors.ink,
            ),
          ),
          if (next.isNotEmpty) ...[
            const SizedBox(height: Space.half),
            RecurringTag(RecurringWords.next(next), color: color),
          ],
        ],
      );
}

/// A small rounded tag in [color]'s tint: the next date.
class RecurringTag extends StatelessWidget {
  const RecurringTag(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.s2,
      vertical: Space.half,
    ),
    decoration: BoxDecoration(
      color: tintOf(color, 0.22),
      borderRadius: BorderRadius.circular(Radii.small),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: TextSize.caption,
        fontWeight: FontWeight.w800,
        color: deepOf(color),
      ),
    ),
  );
}

/// A small grey cell along the bottom: a label over a figure.
class RecurringFigureCell extends StatelessWidget {
  const RecurringFigureCell({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  /// What the figure is set in.
  static const figureStyle = TextStyle(
    fontSize: TextSize.body,
    fontWeight: FontWeight.w800,
  );

  /// What the cell takes across besides its figure: its padding.
  static const across = Space.s3 + Space.s2;

  @override
  Widget build(BuildContext context) {
    return ColorCard(
      color: AppColors.faint,
      amount: 0.22,
      radius: Radii.large,
      onTap: onTap,
      label: '$label $value',
      padding: const EdgeInsets.fromLTRB(
        Space.s3,
        Space.s2,
        Space.s2,
        Space.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OneLine(
            label,
            style: const TextStyle(
              fontSize: TextSize.caption,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.half),
          OneLine(value, style: figureStyle),
        ],
      ),
    );
  }
}
