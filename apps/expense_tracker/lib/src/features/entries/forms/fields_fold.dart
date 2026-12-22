import 'package:flutter/material.dart';
import 'package:design/components.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/motion.dart';

/// Fields that fold away under one line: [closed] says what is in them,
/// a tap on it ([onToggle]) opens or closes them, and [body] shows while
/// [open]. While [viewing] an entry there is nothing to open or close:
/// [body] shows, with no heading repeating it. [headingKey] marks the
/// line to tap.
class FieldsFold extends StatelessWidget {
  const FieldsFold({
    super.key,
    this.headingKey,
    required this.closed,
    required this.open,
    required this.viewing,
    required this.onToggle,
    required this.body,
  });

  final Key? headingKey;
  final String closed;
  final bool open;
  final bool viewing;
  final VoidCallback onToggle;
  final List<Widget> body;

  @override
  Widget build(BuildContext context) {
    if (viewing) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.s1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: body,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FoldHeading(closed, key: headingKey, open: open, onTap: onToggle),
        MotionSize(
          duration: Motion.short4,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: open
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: body,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// The line that opens a fold of a form, 48 dp to tap: what is in it or
/// can be, and an arrow, up while it is [open].
class FoldHeading extends StatelessWidget {
  const FoldHeading(
    this.words, {
    super.key,
    this.open = false,
    required this.onTap,
  });

  final String words;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(Radii.medium),
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: Space.target),
      padding: const EdgeInsets.symmetric(horizontal: Space.s1),
      child: Row(
        children: [
          const GlyphIcon(Glyph.note, size: 18, color: AppColors.muted),
          const SizedBox(width: Space.s2),
          Expanded(
            child: WholeText(
              words,
              style: TextStyle(
                fontSize: TextSize.body,
                fontWeight: open ? FontWeight.w700 : FontWeight.w600,
                color: open ? AppColors.ink : AppColors.muted,
              ),
            ),
          ),
          RotatedBox(
            quarterTurns: open ? 3 : 1,
            child: const GlyphIcon(
              Glyph.next,
              size: 16,
              color: AppColors.faint,
            ),
          ),
        ],
      ),
    ),
  );
}
