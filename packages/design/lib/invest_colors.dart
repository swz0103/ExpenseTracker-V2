import 'theme.dart';

/// The colours of 投資 (2026-12-20): a holding's card, and the thick bars
/// of the dividends expected, each running from a lighter end to a deeper
/// one on a quiet track.
abstract final class InvestColors {
  /// A holding's card, a solid quiet violet grey: a close in red or green
  /// and the muted words under it read at 4.5:1 on it, and the words at
  /// 7:1 under 高對比, where they are the ones that deepen.
  static const card = Shade(0xFFDCE0EA, 0xFF384152);

  /// The rest of a bar's row, after the bar; clearer under 高對比.
  static const track = Shade(
    0xFFE6E9EE,
    0xFF3B464E,
    lightHigh: 0xFFCDD3DB,
    darkHigh: 0xFF55626B,
  );

  /// A holding's bar, from its start to its end.
  static const bar = [Shade(0xFFB3A6DA, 0xFF7A6FA0), Palette.violet];

  /// The bar of the holding that pays most, in the gold of 股息.
  static const mostBar = [Shade(0xFFE3C778, 0xFF8F7638), Palette.gold];

  /// The parts of the ring, the largest holding first: each reads apart
  /// from the one beside it to the colour blind too. The rest, together,
  /// are [others].
  static const parts = [
    Palette.indigo,
    Palette.orange,
    Palette.blue,
    Palette.gold,
    Palette.violet,
  ];
  static const others = Palette.slate;
}
