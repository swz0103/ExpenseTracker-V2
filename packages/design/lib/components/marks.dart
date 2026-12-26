import 'package:flutter/material.dart';

import '../display/amount.dart';
import '../controls.dart';
import '../glyphs.dart';
import '../haptics.dart';
import '../theme.dart';
import '../components.dart';
import '../shape.dart';
import '../spacing.dart';
import '../motion.dart';

// The square and round icons, the tick-in-a-circle switch, and small
// marks: a legend key, a pill of words, a ring for a share.

/// An icon in white on a rounded square of solid [color] (near black on
/// a fill white does not read on, [marksOn]): the mark of a category, a
/// setting or a tool. On the dark theme, the icon in [color] on a deep
/// tint of it, as an account's card has it, not a pale block.
class SquareIcon extends StatelessWidget {
  const SquareIcon(this.glyph, this.color, {super.key, this.size = 44});

  final Glyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final across = size * iconGrowth(context);
    return Container(
      width: across,
      height: across,
      decoration: BoxDecoration(
        color: solidFill(color),
        borderRadius: BorderRadius.circular(across * 0.3),
      ),
      alignment: Alignment.center,
      child: GlyphIcon(
        glyph,
        size: size * 0.5,
        color: solidMark(color),
        tinted: false,
      ),
    );
  }
}

/// The switch of every setting: a 28 dp circle with a tick. On, it is
/// solid [color] with a white tick; off, a pale circle with a pale tick.
class TickSwitch extends StatelessWidget {
  const TickSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.color = AppColors.accent,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// What the screen reader says, such as 到期提醒.
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Semantics(
      toggled: value,
      label: label,
      child: TapArea(
        onTap: change == null
            ? null
            : () {
                Haptics.selection();
                change(!value);
              },
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.short3),
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            // Off is an empty ring, its tick gone: a fainter one was taken
            // for on (A56, G37). Its grey shows on a card and on a sheet of
            // the dark theme, where a tint would be lost on both.
            color: value ? solidFill(color) : null,
            border: value
                ? null
                : Border.all(
                    color: Shade.dark ? AppColors.faint : tintOf(color, 0.55),
                    width: 2,
                  ),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: value
              ? GlyphIcon(
                  Glyph.check,
                  size: 16,
                  weight: 2.2,
                  tinted: false,
                  color: solidMark(color),
                )
              : null,
        ),
      ),
    );
  }
}

/// A row with a [TickSwitch] in it, all of which turns the switch: a tap
/// anywhere on it, at least 48 dp high, read out once as [label] and
/// whether it is on.
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.child,
    this.radius = 14,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final VoidCallback? tap = change == null
        ? null
        : () {
            Haptics.selection();
            change(!value);
          };
    return ReadAsButton(
      toggled: value,
      label: label,
      onTap: tap,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Space.target),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// An icon on a soft circle of its own colour: the mark of a row in a
/// list or a menu ([SquareIcon] is for cards and blocks).
class RoundIcon extends StatelessWidget {
  const RoundIcon(
    this.icon,
    this.color, {
    super.key,
    this.size = 40,
    this.filled = false,
  }) : letter = null;

  /// A letter, such as a merchant's first, in place of an icon.
  const RoundIcon.letter(
    String this.letter,
    this.color, {
    super.key,
    this.size = 40,
  }) : icon = Glyph.store,
       filled = false;

  final Glyph icon;
  final String? letter;
  final Color color;
  final double size;

  /// Solid colour with a light icon, for the chosen option.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final across = size * iconGrowth(context);
    return Container(
      width: across,
      height: across,
      decoration: BoxDecoration(
        color: filled ? solidFill(color) : tintOf(color, 0.18),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: switch (letter) {
        // The row says the merchant already.
        final letter? => ExcludeSemantics(
          child: Text(
            letter,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: across * 0.44,
              height: 1,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
        null => GlyphIcon(
          icon,
          size: size * 0.55,
          color: filled ? solidMark(color) : color,
        ),
      },
    );
  }
}

/// A legend mark, a dot, a short line or two dashes, with its label.
class LegendKey extends StatelessWidget {
  const LegendKey(
    this.color,
    this.label, {
    super.key,
    this.line = false,
    this.dashed = false,
  });

  final Color color;
  final String label;
  final bool line;

  /// Whether it names a dashed line, as a `TrendLine`'s goal.
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, width)
            in (dashed ? const [5.0, 5.0] : [line ? 12.0 : 8.0]).indexed) ...[
          if (i > 0) const SizedBox(width: Space.half),
          Container(
            width: width,
            height: line || dashed ? 2.5 : 8,
            decoration: BoxDecoration(
              // A line over bars is lighter than they are when dark.
              color: line ? color : markOf(color),
              borderRadius: BorderRadius.circular(Radii.extraSmall),
            ),
          ),
        ],
        const SizedBox(width: Space.s1),
        // Shrinks a little on a narrow line before it wraps under itself.
        Flexible(child: OneLine(label, style: mutedSmall)),
      ],
    );
  }
}

/// A small rounded label, such as 「結餘率 66%」.
class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    this.color = AppColors.accent,
    this.amount,
    this.hidden = false,
    this.tinted = false,
    this.sense = AmountSense.signed,
  });

  final String text;
  final Color color;

  /// Drawn on a strong tint of [color], in words of it that read there at
  /// 4.5:1 ([badgeOf]).
  final bool tinted;

  /// An amount with a sign written in [text], read out with its
  /// direction in words rather than the sign ([readOut]); dots, read as
  /// hidden, while [hidden].
  final int? amount;
  final bool hidden;

  /// How [amount] reads: 正／負 by default, 漲／跌 for a market's move.
  final AmountSense sense;

  @override
  Widget build(BuildContext context) {
    final (:ground, :words) = tinted
        ? badgeOf(color)
        : (ground: AppColors.glass, words: color);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s2,
        vertical: Space.half,
      ),
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Text(
        text,
        semanticsLabel: switch (amount) {
          final amount? => readOut(text, amount, sense: sense, hidden: hidden),
          null => null,
        },
        maxLines: 1,
        softWrap: false,
        style: TextStyle(fontSize: TextSize.caption, color: words),
      ),
    );
  }
}

/// One segment for each of [days], the month's days: the [passed] ones
/// filled in [color], the last of them darker when it is [today], the
/// rest pale. 預算's main card; 首頁's 還能花 draws ten, filled as far as
/// the budget is used.
class DayBar extends StatelessWidget {
  const DayBar({
    super.key,
    required this.passed,
    required this.days,
    required this.today,
    this.color = AppColors.accent,
    this.height = 14,
  });

  final int passed;
  final int days;
  final bool today;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (var d = 1; d <= days; d++) ...[
              if (d > 1) const SizedBox(width: Space.half),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Radii.extraSmall),
                    color: d > passed
                        ? AppColors.white
                        : today && d == passed
                        ? AppColors.ink
                        : markOf(color),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Words with a small mark in their own colour before them, or [after]
/// them: 「✓ 資料夾」 drawn, as the letters of a font's own signs look
/// different from phone to phone. The mark is as tall as the words.
class MarkedWords extends StatelessWidget {
  const MarkedWords(
    this.glyph,
    this.words, {
    super.key,
    required this.style,
    this.after = false,
  });

  final Glyph glyph;
  final String words;
  final TextStyle style;
  final bool after;

  @override
  Widget build(BuildContext context) {
    // An icon grows with large text by itself, though less than words.
    final size =
        drawnSize(context, style.fontSize ?? TextSize.body) /
        iconGrowth(context);
    final mark = GlyphIcon(glyph, size: size, color: style.color);
    const gap = SizedBox(width: Space.s1);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!after) ...[mark, gap],
        Flexible(child: WholeText(words, style: style)),
        if (after) ...[gap, mark],
      ],
    );
  }
}
