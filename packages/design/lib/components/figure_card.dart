import 'package:flutter/material.dart';

import '../sizes.dart';
import '../controls.dart';
import '../glyphs.dart';
import '../haptics.dart';
import '../theme.dart';
import '../components.dart';
import '../shape.dart';
import '../spacing.dart';

// Cards that carry a figure, their row, the cells under a main figure,
// the grey group of rows, section and form titles, and small marks.

/// A small card with a figure, in the tint of [color]: its mark on a
/// solid square at the top left with [label] beside it, then the figure
/// ([value]) and a line ([sub]) under it; [lead] goes to its left and
/// [child] underneath. The 還能花, 下一筆扣款 and 投資今日 cards of 首頁.
class FigureCard extends StatelessWidget {
  const FigureCard({
    super.key,
    required this.icon,
    required this.label,
    this.color = AppColors.accent,
    this.value,
    this.spokenValue,
    this.valueColor = AppColors.ink,
    this.size,
    this.sub,
    this.trailing,
    this.lead,
    this.child,
    this.onTap,
  });

  final Glyph icon;
  final String label;
  final Color color;
  final String? value;

  /// What a screen reader says for [value] when it is an amount with a
  /// sign: its direction in words.
  final String? spokenValue;
  final Color valueColor;

  /// The figure's size; [TextSize.heading] when null.
  final double? size;
  final String? sub;
  final Widget? trailing;
  final Widget? lead;
  final Widget? child;
  final VoidCallback? onTap;

  /// What the figure is set in, at [size] or [TextSize.heading].
  static TextStyle figureStyle({double? size, Color? color}) => TextStyle(
    fontSize: size ?? TextSize.heading,
    fontWeight: FontWeight.w800,
    height: 1.2,
    color: color,
  );

  /// The [FigureFit] of cards that show [figures] at the plain size,
  /// with nothing beside them: one to a row when they do not fit.
  static FigureFit fitOf(List<String> figures) =>
      FigureFit(figures, figureStyle(), across: padding.horizontal);

  /// The card's padding, which [fitOf] reads too.
  static const padding = EdgeInsets.fromLTRB(
    Space.s4,
    Space.s3,
    Space.s4,
    Space.s3,
  );

  @override
  Widget build(BuildContext context) {
    final figure = value;
    final note = sub;
    final side = lead;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (figure != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              figure,
              semanticsLabel: spokenValue,
              style: figureStyle(size: size, color: valueColor),
            ),
          ),
        if (note != null) OneLine(note, style: mutedSmall),
      ],
    );
    return ColorCard(
      color: color,
      radius: Radii.largeIncreased,
      padding: padding,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SquareIcon(icon, color, size: IconTile.small),
              const SizedBox(width: Space.s2),
              Expanded(
                child: OneLine(
                  label,
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: deepOf(color),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: Space.s2),
          if (side != null)
            // Beside the figure when there is room for both, over it on a
            // narrow phone or with large text, rather than the figure
            // shrinking to fit.
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [side, text],
            )
          else
            text,
          ?child,
        ],
      ),
    );
  }
}

/// A page's main figure on its [HeroCard]: the mark and [label] on top,
/// then the large figure with [trailing] (such as 比上月 or 結餘率) right
/// beside it, level with the number, and [child] (often [FigureCells])
/// underneath.
class HeroFigure extends StatelessWidget {
  const HeroFigure({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor = AppColors.ink,
    this.size,
    this.sub,
    this.beside,
    this.trailing,
    this.lead,
    this.child,
    this.end,
    this.onTap,
    this.spoken,
  });

  final Glyph icon;
  final String label;
  final String value;

  /// A line under the figure, such as when a statement is due.
  final String? sub;
  final Color valueColor;

  /// The figure's size; [TextSize.big] when null.
  final double? size;

  /// Right after the label, such as the eye that hides the amounts.
  final Widget? beside;

  /// Right after the figure, on its line.
  final Widget? trailing;

  /// To the left of the figure, such as an account's mark.
  final Widget? lead;
  final Widget? child;

  /// At the top right, such as what a tap on the card opens (走勢 ›).
  final Widget? end;

  /// What a tap anywhere on the card opens; [spoken] is then what a
  /// screen reader says for the whole of it, its figures in words.
  final VoidCallback? onTap;
  final String? spoken;

  @override
  Widget build(BuildContext context) {
    return HeroCard(
      onTap: onTap,
      spoken: spoken,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SquareIcon(icon, AppColors.accent, size: IconTile.small),
              const SizedBox(width: Space.s2),
              if (end case final end?) ...[
                Expanded(
                  child: Row(
                    children: [
                      Flexible(child: OneLine(label, style: accentLabel)),
                      ?beside,
                    ],
                  ),
                ),
                const SizedBox(width: Space.s2),
                end,
              ] else ...[
                Flexible(child: OneLine(label, style: accentLabel)),
                ?beside,
              ],
            ],
          ),
          const SizedBox(height: Space.s2),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ?lead,
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: size ?? TextSize.big,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    color: valueColor,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          if (sub case final note?) ...[
            const SizedBox(height: Space.half),
            OneLine(note, style: mutedSmall),
          ],
          ?child,
        ],
      ),
    );
  }
}

/// Two or three small figures side by side under a main figure, each on
/// a tinted cell of its own colour with its mark and label.
class FigureCells extends StatelessWidget {
  const FigureCells(this.items, {super.key});

  /// Mark, label, figure and its colour.
  final List<(Glyph, String, String, Color)> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.s4),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (icon, label, value, color)) in items.indexed) ...[
              if (i > 0) const SizedBox(width: Space.s2),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                    Space.s2,
                    Space.s2,
                    Space.s2,
                    Space.s2,
                  ),
                  decoration: BoxDecoration(
                    color: tintOf(color, 0.16),
                    borderRadius: BorderRadius.circular(Radii.large),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GlyphIcon(icon, size: 14, color: deepOf(color)),
                          const SizedBox(width: Space.s1),
                          Expanded(child: OneLine(label, style: mutedCaption)),
                        ],
                      ),
                      const SizedBox(height: Space.half),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          value,
                          style: TextStyle(
                            fontSize: TextSize.body,
                            fontWeight: FontWeight.w800,
                            color: deepOf(color),
                          ),
                        ),
                      ),
                    ],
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

/// Cards side by side, as tall as the tallest; one under another when
/// [fit] says their figures do not fit side by side.
class CardRow extends StatelessWidget {
  const CardRow(this.cards, {super.key, this.fit});

  final List<Widget> cards;
  final FigureFit? fit;

  @override
  Widget build(BuildContext context) {
    final fit = this.fit;
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: fit == null
          ? _side()
          : LayoutBuilder(
              builder: (context, box) {
                final card =
                    (box.maxWidth - Space.s2 * (cards.length - 1)) /
                    cards.length;
                return fit.within(context, card) ? _side() : _stacked();
              },
            ),
    );
  }

  Widget _side() => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, card) in cards.indexed) ...[
          if (i > 0) const SizedBox(width: Space.s2),
          Expanded(child: card),
        ],
      ],
    ),
  );

  Widget _stacked() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, card) in cards.indexed) ...[
        if (i > 0) const SizedBox(height: Space.s2),
        card,
      ],
    ],
  );
}

/// Rows grouped on a flat light grey, no shadow: a day of entries, a
/// list of accounts or of a statement's charges.
///
/// A long list can draw its box a row at a time, each row a slice of it
/// ([top] and [bottom] say whether a slice is the first or the last), so
/// only the rows on screen are built.
class GroupBox extends StatelessWidget {
  const GroupBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.s4),
    this.onTap,
    this.color = AppColors.group,
    this.top = true,
    this.bottom = true,
  });

  final Widget child;

  /// The box's fill; white for a button on the page itself.
  final Color color;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  /// Whether this is the box's top, with its round corners; false for a
  /// slice under another.
  final bool top;

  /// Whether this is the box's bottom, with its round corners; false for
  /// a slice with another under it.
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(Radii.large);
    final radius = BorderRadius.vertical(
      top: top ? round : Radius.zero,
      bottom: bottom ? round : Radius.zero,
    );
    final tap = onTap;
    final group = Material(
      color: color,
      borderRadius: radius,
      clipBehavior: top || bottom ? Clip.antiAlias : Clip.hardEdge,
      child: tap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              borderRadius: radius,
              onTap: () {
                Haptics.selection();
                tap();
              },
              child: Padding(padding: padding, child: child),
            ),
    );
    return tap == null ? group : Pressable(depth: 0.985, child: group);
  }
}

/// A section's title: bold on the left, and [trailing] (a few words or
/// ›) on the right; no rule, the space above sets it apart.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.s6, bottom: Space.s2),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: OneLine(
                title,
                style: const TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A group of a form: a small title over [child], whose choices sit on
/// a flat light grey of their own, so 類型, 圖示 and 幣別 read as three
/// separate groups.
class FormGroup extends StatelessWidget {
  const FormGroup({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final head = title;
    return Padding(
      padding: const EdgeInsets.only(top: Space.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (head != null)
            Padding(
              padding: const EdgeInsets.only(left: Space.s1, bottom: Space.s2),
              child: OneLine(
                head,
                style: const TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.group,
              borderRadius: BorderRadius.circular(Radii.large),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Space.s2),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// An amount to tap in large figures, such as 每月額度 NT$ 15,000: its
/// [unit] (NT$, USD) beside the [figure], shrunk to fit its width. When
/// the two together would be shrunk below three quarters of their size,
/// as a large book's nine digits on a small phone or with larger text,
/// the unit goes above the figure, which then has the whole width; and
/// if even then the figure would be shrunk below six tenths, what the
/// layout checks call too small to read, it is set a size smaller
/// ([TextSize.big]): the hero's 66 dp at 150% are wider than a small
/// phone at six tenths (review 132). Measured with [wordsWidth], which
/// keeps each width: built again with the same amount, it measures
/// nothing (review 140).
class AmountFigure extends StatelessWidget {
  const AmountFigure({
    super.key,
    required this.unit,
    required this.figure,
    this.color,
  });

  final String unit;
  final String figure;
  final Color? color;

  /// How far the unit and figure shrink side by side, as [OneLine].
  static const _beside = FigureScale.beside;

  /// Six tenths: what the layout checks call too small to read.
  static const _least = FigureScale.least;

  static const _unitStyle = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w700,
  );

  TextStyle _figureStyle(double size) =>
      TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxWidth;
      var gap = ' ';
      var size = TextSize.hero;
      if (room.isFinite) {
        final unitWidth = wordsWidth(context, '$unit ', _unitStyle);
        final hero = wordsWidth(context, figure, _figureStyle(size));
        if ((unitWidth + hero) * _beside > room) {
          gap = '\n';
          if (hero * _least > room) size = TextSize.big;
        }
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$unit$gap', style: _unitStyle),
                TextSpan(text: figure, style: _figureStyle(size)),
              ],
            ),
          ),
        ),
      );
    },
  );
}
