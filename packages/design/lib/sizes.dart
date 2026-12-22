/// The sizes of icon tiles and controls, as `Space` is for gaps (R2 D3,
/// review 55 #7). A page picks a step by what the thing is, never a
/// number; the tap minimum itself is `Space.target`.
library;

/// How large a `SquareIcon` or `RoundIcon` tile is drawn; its glyph is
/// half of that.
abstract final class IconTile {
  /// Beside a line of words, in a section's heading.
  static const inline = 24.0;

  /// A card's or a row's small mark.
  static const small = 28.0;

  /// A row in a list: an account, a recurring item, a setting.
  static const row = 32.0;

  /// The default tile.
  static const medium = 36.0;

  /// The thing a form is about, beside its name.
  static const large = 40.0;

  /// The head of a page or a card.
  static const hero = 44.0;

  /// The one thing being edited, at the top of its editor.
  static const feature = 52.0;
}

/// The sizes of controls that are not a tap minimum: rows, chips and
/// fixed-width pills.
abstract final class Controls {
  /// A button as it looks; it is pressed anywhere in 48 dp.
  static const button = 34.0;

  /// A chip's height, and a small square stepper beside a figure.
  static const chip = 32.0;

  /// A row of a list or of choices.
  static const row = 48.0;

  /// A card to choose, taller than a row.
  static const tall = 48.0;

  /// A tall field holding a figure and its words.
  static const field = 52.0;

  /// The least width of a button of words, so 好 is not a sliver.
  static const wordWidth = 64.0;

  /// The pill beside a price with its change, wide enough for -10.00%.
  static const changePill = 60.0;

  /// A card in a sideways row of choices (a booking to refund).
  static const card = 124.0;
}
