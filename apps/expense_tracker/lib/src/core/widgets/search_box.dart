import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../messages/settings_messages.dart';

/// How long a search waits after the last letter typed before the book
/// is searched again: typing a word searches once, not once per letter.
/// 紀錄's search and 搜尋 wait alike.
// Exception to the motion scale: a wait (a Timer's), not a movement.
const searchPause = Duration(milliseconds: 250);

/// The look of a box to search in: a white pill with a magnifier and
/// what may be typed ([hint]), and a clear button once something is
/// ([onClear], null while nothing is).
InputDecoration searchBoxLook(
  BuildContext context, {
  required String hint,
  required VoidCallback? onClear,
}) => InputDecoration(
  hintText: hint,
  hintMaxLines: hintLines(context),
  isDense: true,
  filled: true,
  fillColor: AppColors.white,
  contentPadding: const EdgeInsets.symmetric(vertical: Space.s4),
  prefixIcon: const Padding(
    padding: EdgeInsets.all(Space.s3),
    child: GlyphIcon(Glyph.search, size: 18, color: AppColors.muted),
  ),
  suffixIcon: onClear == null
      ? null
      : IconButton(
          tooltip: SettingsWords.clearSearch,
          onPressed: onClear,
          icon: const GlyphIcon(Glyph.close, size: 16, color: AppColors.muted),
        ),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.large),
    borderSide: BorderSide.none,
  ),
);
