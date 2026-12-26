import 'dart:ui';

import 'theme.dart';

/// The grounds of what can be pressed. On the dark theme each is lighter
/// than what it lies on (2026-12-22), a page, a sheet or a card, so a
/// button is seen as one; what is only let into a card, such as a label
/// or an empty track, is darker than it. Words on them are in ink, the
/// quiet ones too ([quiet], [pressInk]): muted and coloured words do not
/// read at 4.5:1 there.
abstract final class PressColors {
  static const _dark = 0xFF3E4D54;

  /// A button straight on the page: white, or a clear step lighter than a
  /// card on the dark theme.
  static const button = Shade(0xFFFFFFFF, _dark);

  /// One to choose among others, or a quiet button, on a page or a sheet.
  static const choice = Shade(0xFFE9ECEA, _dark);

  /// A pill or a calculator's key, a little bluer on the light theme.
  static const pill = Shade(0xFFE0E6E5, _dark);

  /// A figure to tap and type, such as 股數.
  static const figure = Shade(0xFFE8EBE7, _dark);

  /// What can be pressed on a card, a grey or a coloured one: white, or a
  /// thin light over the card's own colour.
  static const raised = Shade(0xFFFFFFFF, 0x17D5E6EE);

  /// [raised], thinner on the light theme: a figure of a form to change,
  /// and the block behind a card's ⋯.
  static const glass = Shade(0xC0FFFFFF, 0x17D5E6EE);
  static const mist = Shade(0x33FFFFFF, 0x17D5E6EE);

  /// A round button over two cards at once (`SwapButton`), and its mark:
  /// lighter than the cards on the dark theme.
  static const over = Shade(0xFFFFFFFF, 0xFF56656E);
  static const overMark = Shade(0xFF356672, 0xFFE7ECEE);

  /// The strip the number keys of 記一筆 stand on, a key on it, and the
  /// keys that do something, as the calculator's are.
  static const pad = Shade(0xFFE8EBE7, 0xFF252D31);
  static const padKey = Shade(0xFFF3F4F1, _dark);
  static const padSide = Shade(0xFFD8E1E2, 0xFF2D4F5D);

  /// Words in the interface colour on any of these; ink on the dark theme.
  static const accent = Shade(0xFF35657A, 0xFFB9C3C7, darkHigh: 0xFFEEF2F3);

  /// Quiet words on any of these: [AppColors.muted], or ink on the dark
  /// theme.
  static const quiet = Shade(
    0xFF525D63,
    0xFFB9C3C7,
    lightHigh: 0xFF363F44,
    darkHigh: 0xFFEEF2F3,
  );
}

/// Words on a ground of [PressColors]: in [color] on the light theme, in
/// ink on the dark one.
Color pressInk(Color color) => Shade.dark ? AppColors.ink : color;
