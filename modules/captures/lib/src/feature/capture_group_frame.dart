import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

/// The card a group of 通知匣 stands on, in the colour of its [look]: its
/// [name] and [button] at the head, and [count] rows under it, each as
/// [row] draws it, a line between two. Of a long one only the first [few]
/// are shown until [onAll].
class CaptureGroupFrame extends StatelessWidget {
  const CaptureGroupFrame({
    super.key,
    required this.look,
    required this.name,
    required this.count,
    required this.row,
    this.button,
    this.onAll,
  });

  /// How many rows a group of more than [most] begins with.
  static const few = 5;
  static const most = 8;

  final (Glyph, Color) look;
  final String name;
  final Widget? button;
  final int count;
  final Widget Function(BuildContext context, int i) row;

  /// Shows the rest of a long group; null once all of it is.
  final VoidCallback? onAll;

  bool get _short => onAll != null && count > most;

  @override
  Widget build(BuildContext context) {
    final (glyph, color) = look;
    return ColorCard(
      color: color,
      amount: 0.14,
      radius: Radii.largeIncreased,
      // A tick is pressed in more room than it is drawn in: the card's
      // side gives it back.
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s1,
        Space.s1,
        Space.s1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Space.s10),
            child: Row(
              children: [
                GlyphIcon(glyph, size: 18, color: deepOf(color)),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: OneLine(
                      name,
                      style: TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w800,
                        color: deepOf(color),
                      ),
                    ),
                  ),
                ),
                ?button,
              ],
            ),
          ),
          for (var i = 0; i < (_short ? few : count); i++) ...[
            if (i > 0)
              Container(
                height: 1,
                margin: const EdgeInsets.only(
                  left: IconTile.medium + Space.s3,
                  right: Space.s3,
                ),
                color: color.withValues(alpha: 0.14),
              ),
            row(context, i),
          ],
          if (_short)
            Align(
              child: TextButton(
                onPressed: onAll,
                child: Text(CaptureWords.all(count)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The small button at a group's head, such as 選卡片 or what pays the
/// invoices, or at the end of a row with no tick.
class CaptureGroupButton extends StatelessWidget {
  const CaptureGroupButton(this.label, this.onTap, {super.key, this.spoken});

  final String label;
  final VoidCallback onTap;

  /// [label] as a screen reader says it, where it alone does not tell.
  final String? spoken;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: Space.s2),
    child: TextButton(
      onPressed: onTap,
      style: wordButton(
        PressColors.accent,
        fill: PressColors.raised,
        minimumSize: const Size(0, Controls.chip),
        radius: Radii.full,
        padding: const EdgeInsets.symmetric(horizontal: Space.s3),
      ),
      child: Text(
        label,
        semanticsLabel: spoken,
        style: const TextStyle(
          fontSize: TextSize.small,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}
