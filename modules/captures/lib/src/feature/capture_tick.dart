import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

/// The round tick at a row's right: solid with its ✓ when [on], an empty
/// circle when not; pressed in a wider area than it is drawn in.
class CaptureTick extends StatelessWidget {
  const CaptureTick({
    super.key,
    required this.on,
    required this.shop,
    required this.onTap,
  });

  final bool on;

  /// What is ticked, as a screen reader says it.
  final String shop;
  final VoidCallback onTap;

  static const _size = 26.0;

  @override
  Widget build(BuildContext context) => TapArea(
    label: CaptureWords.tick(shop),
    selected: on,
    onTap: onTap,
    child: Center(
      child: Container(
        width: _size,
        height: _size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? solidFill(AppColors.accent) : PressColors.raised,
          shape: BoxShape.circle,
        ),
        child: on
            ? GlyphIcon(
                Glyph.check,
                size: 16,
                color: solidInk(AppColors.accent),
              )
            : null,
      ),
    ),
  );
}
