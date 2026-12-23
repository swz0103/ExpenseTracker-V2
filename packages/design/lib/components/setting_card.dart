import 'package:flutter/material.dart';

import '../components.dart';
import '../findable.dart';
import '../glyphs.dart';
import '../setting_topic.dart';
import '../shape.dart';
import '../sizes.dart';
import '../spacing.dart';
import '../theme.dart';

// The settings' cards: all on one grey, each told apart by its icon.

/// An icon on a light tint of its own [color]: the mark of a setting,
/// quieter than [SquareIcon]'s solid square, so a page of them reads as
/// one list and not as many colours (2026-12-20).
class TintedIcon extends StatelessWidget {
  const TintedIcon(
    this.glyph,
    this.color, {
    super.key,
    this.size = IconTile.row,
  });

  final Glyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: tintOf(color, 0.3),
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    alignment: Alignment.center,
    child: GlyphIcon(
      glyph,
      size: size * 0.55,
      color: deepOf(color),
      tinted: false,
    ),
  );
}

/// A card laid across on the settings' grey: a [TintedIcon] on the left,
/// the name with one line of state under it, and [trailing], such as a
/// switch, at the right.
class AcrossCard extends StatelessWidget {
  const AcrossCard({
    super.key,
    required this.glyph,
    required this.color,
    required this.title,
    this.detail,
    this.trailing,
    this.onTap,
    this.label,
    this.half = false,
  });

  final Glyph glyph;

  /// The icon's own colour; the card's ground and words have none of it.
  final Color color;
  final String title;

  /// How it stands, or what it does; none for a plain action.
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// What a screen reader says for the whole card ([ColorCard.label]).
  final String? label;

  /// Two to a row: a smaller icon and tighter gaps, so a name of five
  /// characters keeps its size on a small phone.
  final bool half;

  static const titleStyle = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
  );
  static const detailStyle = mutedSmall;

  /// The most characters a state may have and stay on one line, shrunk
  /// a little when it must; a sentence longer than that wraps.
  static const _short = 12;

  /// Whether every name and state of [cards] fits a [half] card in a grid
  /// [width] wide with [gap] between its two columns: the names shrunk by
  /// a tenth at most, the states by what [OneLine] shrinks before it cuts.
  static bool twoFit(
    BuildContext context,
    double width,
    Iterable<(String, String)> cards, {
    required double gap,
  }) {
    final room =
        (width - gap) / 2 - _padding(true).horizontal - IconTile.small - _near;
    return cards.every(
      (card) =>
          wordsWidth(context, card.$1, titleStyle) * FigureScale.card <= room &&
          wordsWidth(context, card.$2, detailStyle) * FigureScale.beside <=
              room,
    );
  }

  static const _near = Space.s2;

  static EdgeInsets _padding(bool half) => EdgeInsets.fromLTRB(
    Space.s3,
    Space.s2,
    half ? Space.s1 : Space.s2,
    Space.s2,
  );

  @override
  Widget build(BuildContext context) => ColorCard(
    color: color,
    ground: AppColors.surface,
    onTap: onTap,
    label: label,
    radius: Radii.largeIncreased,
    padding: _padding(half),
    child: ConstrainedBox(
      // One with only a name is still 48 dp to press.
      constraints: BoxConstraints(
        minHeight: Space.target - _padding(half).vertical,
      ),
      child: Row(
        children: [
          TintedIcon(glyph, color, size: half ? IconTile.small : IconTile.row),
          SizedBox(width: half ? _near : Space.s3),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OneLine(title, style: titleStyle),
                if (detail case final detail?)
                  half || detail.length <= _short
                      ? OneLine(detail, style: detailStyle)
                      : WholeText(detail, lines: 3, style: detailStyle),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

/// A setting as an [AcrossCard], one to a row: its icon, its name over how
/// it stands, and a [TickSwitch] when it is only on or off. A tap opens
/// its details in a [showCenterPanel]. Search finds it by [topic],
/// declared where the card is built (N8).
class SettingCard extends StatelessWidget {
  const SettingCard({
    super.key,
    required this.topic,
    required this.glyph,
    required this.color,
    required this.title,
    this.detail,
    this.value,
    this.onChanged,
    this.onTap,
  });

  final SettingTopic topic;
  final Glyph glyph;
  final Color color;
  final String title;
  final String? detail;

  /// Whether it is on; null when the card has no switch.
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = value;
    return Findable(
      topic: topic,
      child: AcrossCard(
        glyph: glyph,
        // Switched off, the icon loses its colour: on and off read at a
        // glance, not only by the small tick.
        color: on == false ? AppColors.faint : color,
        title: title,
        detail: detail,
        onTap: onTap,
        trailing: on == null
            ? null
            : TickSwitch(
                value: on,
                color: color,
                label: title,
                onChanged: onChanged,
              ),
      ),
    );
  }
}
