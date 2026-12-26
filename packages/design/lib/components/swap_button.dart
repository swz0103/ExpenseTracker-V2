import 'package:flutter/material.dart';

import '../glyphs.dart';
import '../theme.dart';
import '../words/words.dart';

/// The round button between the two ends of a transfer or of an exchange,
/// which turns them round: raised over both, so it is seen on either.
class SwapButton extends StatelessWidget {
  const SwapButton({
    super.key,
    required this.onPressed,
    this.glyph = Glyph.arrow,
  });

  final VoidCallback onPressed;

  /// An arrow from one to the other, or one each way.
  final Glyph glyph;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: Words.swap,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: PressColors.over,
      elevation: 2,
      shadowColor: AppColors.lift,
    ),
    icon: GlyphIcon(glyph, size: 18, color: PressColors.overMark),
  );
}
