import 'package:flutter/material.dart';

import 'design_system.dart';
import 'glyphs.dart';
import 'shape.dart';
import 'sizes.dart';
import 'spacing.dart';
import 'theme.dart';
import 'words/words.dart';

/// How long a search waits after the last letter typed before the book
/// is searched again: typing a word searches once, not once per letter.
/// 紀錄's search and 搜尋 wait alike.
// Exception to the motion scale: a wait (a Timer's), not a movement.
const searchPause = Duration(milliseconds: 250);

/// The look of a box to search in: a white pill as high as a button
/// ([Controls.button]) in the 48 dp it is pressed in, with a magnifier
/// and what may be typed ([hint]), and a clear button once something is
/// ([onClear], null while nothing is). On a sheet ([onSheet]), white
/// itself, the pill is grey as a sheet's other fields are.
InputDecoration searchBoxLook(
  BuildContext context, {
  required String hint,
  required VoidCallback? onClear,
  bool onSheet = false,
}) => InputDecoration(
  hintText: hint,
  hintMaxLines: hintLines(context),
  // With large text the hint takes lines what is typed does not need.
  maintainHintSize: false,
  isDense: true,
  filled: true,
  fillColor: onSheet ? AppColors.surface : AppColors.field,
  contentPadding: const EdgeInsets.symmetric(vertical: Space.s3),
  prefixIcon: const Padding(
    padding: EdgeInsets.all(Space.s3),
    child: GlyphIcon(Glyph.search, size: 16, color: AppColors.muted),
  ),
  suffixIcon: onClear == null
      ? null
      : IconButton(
          tooltip: Words.clearSearch,
          onPressed: onClear,
          icon: const GlyphIcon(Glyph.close, size: 14, color: AppColors.muted),
        ),
  border: _pill,
);

/// One for every box, so going from one state to another moves nothing.
final _pill = _SearchPill();

/// A search box's fill: its field less the few dp above and under it that
/// are there to be pressed.
class _SearchPill extends OutlineInputBorder {
  _SearchPill()
    : super(
        borderRadius: BorderRadius.circular(Radii.medium),
        borderSide: BorderSide.none,
      );

  static Rect _face(Rect field) =>
      const EdgeInsets.symmetric(vertical: ButtonFace.inset).deflateRect(field);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      super.getInnerPath(_face(rect), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      super.getOuterPath(_face(rect), textDirection: textDirection);

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) => super.paintInterior(
    canvas,
    _face(rect),
    paint,
    textDirection: textDirection,
  );
}
