import 'package:flutter/material.dart';

import '../glyphs.dart';
import '../haptics.dart';
import '../spacing.dart';
import '../theme.dart';
import 'button_face.dart';
import 'colours.dart';
import 'one_line.dart';

/// One of a page's actions in the row under its figures, such as 記一筆,
/// 對帳 or 買進: its mark beside its word, the same on an account's page, a
/// card's, a loan's and a holding's.
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.solid = false,
  });

  final Glyph icon;
  final String label;
  final VoidCallback onTap;

  /// The one to do first, such as 繳卡款: filled in the app's own colour.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final ink = solid ? solidInk(AppColors.accent) : AppColors.ink;
    final glyph = GlyphIcon(
      icon,
      size: 16,
      color: solid ? ink : AppColors.accent,
      tinted: false,
    );
    // Never cut short; a little smaller where three stand side by side.
    final words = OneLine(
      label,
      alignment: Alignment.center,
      style: TextStyle(
        fontSize: TextSize.body,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
    );
    return ButtonFace(
      color: solid ? solidFill(AppColors.accent) : PressColors.button,
      padding: const EdgeInsets.all(Space.s1),
      onTap: () {
        Haptics.selection();
        onTap();
      },
      // The icon beside the word; over it with large text, which needs
      // the whole width.
      child: largeText(context)
          ? Column(mainAxisSize: MainAxisSize.min, children: [glyph, words])
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                glyph,
                const SizedBox(width: Space.s1),
                Flexible(child: words),
              ],
            ),
    );
  }
}
