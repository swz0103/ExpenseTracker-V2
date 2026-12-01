import 'package:flutter/material.dart';

import '../controls.dart';
import '../glyphs.dart';
import '../keys.dart';
import '../shape.dart';
import '../spacing.dart';
import '../theme.dart';
import 'colours.dart';
import 'one_line.dart';

/// A tool on 更多: its icon on a pale rounded square of its colour, its
/// name, and one line on what it is about now.
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.glyph,
    required this.color,
    required this.label,
    required this.detail,
    required this.onTap,
    this.spokenDetail,
  });

  final Glyph glyph;
  final Color color;
  final String label;
  final String detail;

  /// What a screen reader says for [detail] when it is an amount with a
  /// sign: its direction in words.
  final String? spokenDetail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ReadAsButton(
      label: '$label，${spokenDetail ?? detail}',
      onTap: onTap,
      child: Pressable(
        child: InkWell(
          key: Keys.tool(label),
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.largeIncreased),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: Space.s2,
              horizontal: Space.half,
            ),
            child: Column(
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: tintOf(color, 0.2),
                    borderRadius: BorderRadius.circular(Radii.largeIncreased),
                  ),
                  alignment: Alignment.center,
                  child: GlyphIcon(glyph, size: 30, color: color),
                ),
                const SizedBox(height: Space.s2),
                OneLine(
                  label,
                  alignment: Alignment.center,
                  style: const TextStyle(
                    fontSize: TextSize.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: Space.half),
                OneLine(detail, alignment: Alignment.center, style: mutedSmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
