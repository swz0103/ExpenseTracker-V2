import 'package:flutter/painting.dart' show Color;

import '../theme.dart';

/// The flags' colours, a little muted, so a row of them is not a rainbow:
/// one red, one blue and so on for every country.
abstract final class FlagColors {
  static const red = Shade(0xFFC8483F, 0xFFA83C35);
  static const blue = Shade(0xFF34558F, 0xFF2C4778);
  static const gold = Shade(0xFFE9BE55, 0xFFC4A047);
  static const white = Shade(0xFFFAF8F3, 0xFFD2D0CC);
  static const ink = Shade(0xFF2B2F33, 0xFF24282B);
  static const green = Shade(0xFF3B8A62, 0xFF327452);
  static const orange = Shade(0xFFE39A4B, 0xFFBF813F);
  static const brown = Shade(0xFF8A6A3D, 0xFF745933);

  /// Round the flag, so a white one keeps its edge.
  static const edge = Shade(0x1A000000, 0x1AFFFFFF);
}

/// The colours of a place drawn as a postcard (`SceneView`): one blue of
/// the sky, the far, the middle and the near, and one warm light. The
/// chosen one is the same picture at dusk.
final class SceneColors {
  const SceneColors._({
    required this.above,
    required this.below,
    required this.far,
    required this.mid,
    required this.near,
    required this.words,
    required this.figures,
  });

  static const plain = SceneColors._(
    above: Shade(0xFFE6EDEE, 0xFF2B3C45),
    below: Shade(0xFFBFD5DB, 0xFF4A7889),
    far: Shade(0xFFA3C1CB, 0xFF3A6171),
    mid: Shade(0xFF6E9AAA, 0xFF2A4956),
    near: Shade(0xFF34647A, 0xFF192C35),
    words: Shade(0xFF3C5A67, 0xFFA6B0B4, darkHigh: 0xFFEEF2F3),
    figures: AppColors.ink,
  );
  static const chosen = SceneColors._(
    above: Shade(0xFF2F6076, 0xFF2A6F8D),
    below: Shade(0xFF6FA0B2, 0xFF6BA9C0),
    far: Shade(0xFF54879B, 0xFF4A8AA3),
    mid: Shade(0xFF3B6C82, 0xFF2F6478),
    near: Shade(0xFF1D4355, 0xFF17384A),
    words: Shade(0xE6FFFFFF, 0xE6FFFFFF),
    figures: Shade(0xFFFFFFFF, 0xFFFFFFFF),
  );

  /// The sky: one shade as far down as words are written on it ([clear]),
  /// and from there to the ground growing into the other.
  final Shade above;
  final Shade below;
  static const clear = 0.5;

  /// The sky's colour [down] from its top, 0 to 1.
  Color sky(double down) =>
      Color.lerp(above, below, ((down - clear) / (1 - clear)).clamp(0.0, 1.0))!;

  /// What stands in the sky: hills far off, what is nearer, the place
  /// itself.
  final Shade far;
  final Shade mid;
  final Shade near;

  /// Small words and figures written on the sky.
  final Shade words;
  final Shade figures;

  /// The sun, a lit window and a sail; and snow.
  static const light = Shade(0xFFF1B98C, 0xFFE3D3B4);
  static const snow = Shade(0xFFF5F8F8, 0xFFB9CBD2);
}
