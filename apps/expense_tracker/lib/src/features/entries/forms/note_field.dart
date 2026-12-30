import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

/// An entry's note: a box to type in, [lines] tall and growing to three,
/// with [hint] while it is empty. While [viewing], the note is words on
/// the page, once, and nothing when there is none.
class NoteField extends StatelessWidget {
  const NoteField({
    super.key,
    required this.controller,
    required this.viewing,
    this.lines = 1,
    this.hint = '寫點備註…',
    this.fill = AppColors.surface,
    this.hintInk = AppColors.hint,
  });

  final TextEditingController controller;
  final bool viewing;
  final int lines;
  final String hint;
  final Color fill;

  /// The hint's colour, as reads on [fill].
  final Color hintInk;

  @override
  Widget build(BuildContext context) {
    if (viewing) {
      if (controller.text.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.s1, Space.s2, Space.s1, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: Space.half),
              child: GlyphIcon(Glyph.note, size: 18, color: AppColors.muted),
            ),
            const SizedBox(width: Space.s2),
            Expanded(
              child: Text(
                controller.text,
                style: const TextStyle(fontSize: TextSize.body),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: math.max(lines, 3),
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: fill,
          hintStyle: hintText.copyWith(color: hintInk),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Radii.large),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
