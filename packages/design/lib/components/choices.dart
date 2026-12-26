import 'package:core/constants/category_colors.dart';
import 'package:flutter/material.dart';

import '../controls.dart';
import '../glyphs.dart';
import '../shape.dart';
import '../theme.dart';
import 'colours.dart';

// The two ways a form offers a look to choose: a colour, and an icon.
// Every form uses these, so a choice looks and reads out the same
// wherever it is made.

/// The side of the square a choice may be tapped in: Material's least
/// touch target.
const _target = 48.0;

/// A colour to choose: a dot in it, the one chosen ringed in ink with a
/// tick in the colour's own contrast.
class SwatchButton extends StatelessWidget {
  const SwatchButton({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
    this.label,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  /// What a screen reader calls it, with whether it is chosen: the
  /// colour's own name unless given.
  final String? label;

  static String _nameOf(Color color) {
    final at = categoryColorValues.indexOf(color.toARGB32());
    return at < 0 ? '其他顏色' : categoryColorNames[at];
  }

  @override
  Widget build(BuildContext context) {
    return TapArea(
      label: label ?? _nameOf(color),
      selected: selected,
      onTap: onTap,
      child: SizedBox.square(
        dimension: _target,
        child: Center(
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: markOf(color),
              shape: BoxShape.circle,
              border: Border.all(
                // The ✓ alone on the dark theme, which rings nothing.
                color: selected && !Shade.dark ? AppColors.ink : AppColors.none,
                width: 3,
              ),
            ),
            child: selected
                ? GlyphIcon(Glyph.check, size: 20, color: solidInk(color))
                : null,
          ),
        ),
      ),
    );
  }
}

/// An icon to choose, on a rounded square: the one chosen solid in
/// [color] with the icon white, the others on [background] in grey.
class IconChoiceButton extends StatelessWidget {
  const IconChoiceButton({
    super.key,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
    this.label,
    this.size = 44,
    this.background,
  });

  final Glyph icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  /// What a screen reader calls it.
  final String? label;

  /// The side of the square; it is tapped in at least 48 dp.
  final double size;

  /// Under an icon not chosen; [AppColors.surface] when null, white on a grey
  /// group.
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final side = size < _target ? _target : size;
    return TapArea(
      label: label,
      selected: selected,
      onTap: onTap,
      child: SizedBox.square(
        dimension: side,
        child: Center(
          child: IconChoiceSquare(
            icon: icon,
            color: color,
            selected: selected,
            size: size,
            background: background,
          ),
        ),
      ),
    );
  }
}

/// How an [IconChoiceButton] looks, for a choice whose tap area holds
/// more, such as the icon's name under it.
class IconChoiceSquare extends StatelessWidget {
  const IconChoiceSquare({
    super.key,
    required this.icon,
    required this.color,
    required this.selected,
    this.size = 44,
    this.background,
  });

  final Glyph icon;
  final Color color;
  final bool selected;
  final double size;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final rest = background ?? PressColors.choice;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: selected ? solidFill(color) : rest,
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      alignment: Alignment.center,
      child: GlyphIcon(
        icon,
        size: size * 0.5,
        color: selected ? solidInk(color) : AppColors.muted,
        tinted: !selected,
      ),
    );
  }
}

/// A chip chosen among others of [color], such as a merchant, a day or a
/// holding: grey when not [picked]; when picked ringed in [color] on a
/// quiet tint of it ([tintOf]), with words a step deeper ([inkOf], from
/// [deepOf]) that read at 4.5:1 (review 55 #3). On the dark theme it is
/// filled as every picked one there is ([pickedFill]).
class TintedChip extends StatelessWidget {
  const TintedChip({
    super.key,
    required this.color,
    required this.picked,
    required this.child,
    this.radius = Radii.medium,
    this.edge = 1.5,
    this.padding = EdgeInsets.zero,
    this.width,
    this.minHeight = 0,
    this.fill = PressColors.choice,
  });

  final Color color;
  final bool picked;
  final Widget child;

  /// What it stands on while not picked: [PressColors.padKey] on a grey
  /// panel, where the usual grey does not show.
  final Color fill;
  final double radius;

  /// The ring's width when picked.
  final double edge;
  final EdgeInsetsGeometry padding;
  final double? width;

  /// No lower than this; larger words make it taller.
  final double minHeight;

  /// Words on a chip of [color]: [deepOf] it when [picked], the one ink of
  /// a solid fill on the dark theme; else [rest].
  static Color inkOf(
    Color color, {
    required bool picked,
    Color rest = AppColors.ink,
  }) => !picked
      ? pressInk(rest)
      : Shade.dark
      ? solidInk(color)
      : deepOf(color);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      constraints: BoxConstraints(minHeight: minHeight),
      child: Material(
        color: !picked
            ? fill
            : Shade.dark
            ? solidFill(color)
            : tintOf(color, 0.14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: picked && !Shade.dark
              ? BorderSide(color: color, width: edge)
              : BorderSide.none,
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
