import 'package:flutter/material.dart';

import '../sizes.dart';
import '../controls.dart';
import '../glyphs.dart';
import '../haptics.dart';
import '../theme.dart';
import '../components.dart';
import '../shape.dart';
import '../spacing.dart';

// Flat tinted cards, their grid, the main card and the big segment buttons.

/// A flat card in the tint of [color], no shadow: the cards of the
/// settings pages, the tools' tiles, the 預算 blocks.
class ColorCard extends StatelessWidget {
  const ColorCard({
    super.key,
    required this.color,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(Space.s4),
    this.radius = 22,
    this.amount = 0.2,
    this.ground,
    this.label,
    this.spoken,
    this.controlsInside = false,
  });

  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsets padding;
  final double radius;

  /// How much of [color] is in the tint.
  final double amount;

  /// The card's fill itself, in place of a tint of [color]: the grey every
  /// card of the settings stands on.
  final Color? ground;

  /// What the screen reader says for the whole card, in place of the
  /// words inside, so they are not read twice.
  final String? label;

  /// The figures the card shows, in words (`ledger.spoken`), read after
  /// [label]: the words inside are not read, so an amount among them
  /// would otherwise be lost (review 47 2, 3).
  final String? spoken;

  /// The card holds switches or buttons of its own: with a [label], they
  /// are still read and pressed apart, and only the words around them are
  /// read twice.
  final bool controlsInside;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final card = Material(
      color: ground ?? tintOf(color, amount),
      borderRadius: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: shape,
        onTap: onTap == null
            ? null
            : () {
                Haptics.selection();
                onTap!();
              },
        onLongPress: onLongPress,
        child: Padding(
          padding: padding,
          child: label == null || controlsInside
              ? child
              : ExcludeSemantics(child: child),
        ),
      ),
    );
    final framed = label == null
        ? card
        : Semantics(
            container: true,
            // A card not pressed itself would take in the one button inside
            // and be read as that button; a card pressed keeps it apart.
            explicitChildNodes: controlsInside && onTap == null,
            button: onTap != null,
            label: spoken == null ? label : '$label，$spoken',
            child: card,
          );
    return onTap == null ? framed : Pressable(depth: 0.98, child: framed);
  }
}

/// The figures a row of cards holds and what else a card takes across:
/// with [CardGrid.fit] or [CardRow.fit], the cards go one to a row when a
/// figure would be shrunk by more than a tenth to fit its card, as a
/// large book's nine digits are at large text (D160). Laid out so first,
/// not shrunk: the design's rule for what does not fit.
final class FigureFit {
  const FigureFit(this.figures, this.style, {required this.across});

  /// Each figure as its card shows it, such as 剩 15,159,202.
  final List<String> figures;

  /// What the figures are set in.
  final TextStyle style;

  /// What a card takes across besides its figure: its padding and what
  /// stands beside the figure.
  final double across;

  /// Whether every figure fits a card [width] wide, shrunk to [scale] of
  /// its size at most: by a tenth unless said ([FigureScale.card]). Asked at every text size, 100% too: a
  /// large book's figures do not fit two to a row on a small phone even
  /// then. [wordsWidth] keeps what it measured, so a row built again
  /// with the same figures measures nothing (review 140, R140-7).
  bool within(
    BuildContext context,
    double width, {
    double scale = FigureScale.card,
  }) => figures.every(
    (figure) => wordsWidth(context, figure, style) * scale + across <= width,
  );
}

/// Cards two to a row, or [columns], each row as tall as its tallest card,
/// so a card grows with larger text and its neighbour grows with it; as
/// many fewer to a row as [fit] says their figures need, down to one.
class CardGrid extends StatelessWidget {
  const CardGrid(
    this.children, {
    super.key,
    this.columns = 2,
    this.gap = 12,
    this.fit,
  });

  final List<Widget> children;
  final int columns;
  final double gap;
  final FigureFit? fit;

  @override
  Widget build(BuildContext context) {
    final fit = this.fit;
    if (fit == null) {
      return Column(
        children: rowsOf(children, columns: columns, gap: gap),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        var across = columns;
        while (across > 1 &&
            !fit.within(
              context,
              (box.maxWidth - gap * (across - 1)) / across,
            )) {
          across--;
        }
        return Column(
          children: rowsOf(children, columns: across, gap: gap),
        );
      },
    );
  }

  /// The grid's rows, each one widget with [gap] above it but the first:
  /// in a list, a long grid (every merchant) is built a row at a time as
  /// it comes on screen.
  static List<Widget> rowsOf(
    List<Widget> children, {
    int columns = 2,
    double gap = 12,
  }) => [
    for (var i = 0; i < children.length; i += columns)
      Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) SizedBox(width: gap),
                Expanded(
                  child: i + j < children.length
                      ? children[i + j]
                      : const SizedBox(),
                ),
              ],
            ],
          ),
        ),
      ),
  ];
}

/// Big buttons that switch a page between its parts, such as 持股 and
/// 股息, or 收支, 分類, 比較 and 習慣: each its own colour, tinted, the
/// chosen one solid. Two lay their icon beside the word; more, above it.
class BigSegments extends StatelessWidget {
  const BigSegments({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  final List<(Glyph, String, Color)> items;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final stacked = items.length > 2;
    return Row(
      children: [
        for (final (i, (glyph, label, color)) in items.indexed) ...[
          if (i > 0) SizedBox(width: stacked ? 8 : 10),
          Expanded(
            child: _BigSegment(
              glyph: glyph,
              label: label,
              color: color,
              chosen: i == selected,
              stacked: stacked,
              onTap: () => onChanged(i),
            ),
          ),
        ],
      ],
    );
  }
}

class _BigSegment extends StatelessWidget {
  const _BigSegment({
    required this.glyph,
    required this.label,
    required this.color,
    required this.chosen,
    required this.stacked,
    required this.onTap,
  });

  final Glyph glyph;
  final String label;
  final Color color;
  final bool chosen;
  final bool stacked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = chosen ? solidInk(color) : deepOf(color);
    final icon = GlyphIcon(glyph, size: stacked ? 20 : 18, color: ink);
    final word = Text(
      label,
      style: TextStyle(
        fontSize: stacked ? TextSize.small : TextSize.body,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
    );
    return ReadAsButton(
      selected: chosen,
      label: label,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.large),
          boxShadow: chosen && !Shade.dark ? AppColors.tileShadow : null,
        ),
        child: Material(
          color: chosen ? solidFill(color) : tintOf(color),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.large),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.large),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Controls.row),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: Space.s2),
                child: stacked
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          icon,
                          const SizedBox(height: Space.s1),
                          word,
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          icon,
                          const SizedBox(width: Space.s2),
                          word,
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A page's main card: its figures on the soft blue that runs from
/// [AppColors.hero] to [AppColors.tile], with round corners; the same on
/// every page. With [onTap] the whole of it is one button, read out as
/// [spoken].
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(
      Space.s4,
      Space.s3,
      Space.s4,
      Space.s3,
    ),
    this.margin,
    this.onTap,
    this.spoken,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  /// What a screen reader says for the card when it is a button, in place
  /// of the words inside: its figures in words.
  final String? spoken;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.largeIncreased);
    final look = BoxDecoration(
      borderRadius: radius,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.hero, AppColors.tile],
      ),
    );
    final tap = onTap;
    if (tap == null) {
      return Container(
        margin: margin,
        padding: padding,
        decoration: look,
        child: child,
      );
    }
    void press() {
      Haptics.selection();
      tap();
    }

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: Pressable(
        depth: 0.98,
        child: Semantics(
          container: true,
          button: true,
          label: spoken,
          onTap: press,
          excludeSemantics: spoken != null,
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: look,
              child: InkWell(
                borderRadius: radius,
                onTap: press,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
