import 'dart:math';

import 'package:flutter/widgets.dart';

/// The app's type scale: every size words are drawn at, by role. Pages
/// pick a role, never a number, so the same kind of words is the same
/// size everywhere; the phone's text size scales them all alike.
abstract final class TextSize {
  /// A mark's tiny label, such as 到期 under a day.
  static const tiny = 10.0;

  /// A footnote, a legend, a chip's word.
  static const caption = 11.0;

  /// Secondary words beside a heading: a count, a date, a line under a
  /// figure.
  static const small = 12.0;

  /// Words to read: a row's name, a field, a button's word.
  static const body = 13.0;

  /// A card's or a section's title.
  static const title = 14.0;

  /// A page's title and a panel's.
  static const heading = 17.0;

  /// A figure on a card.
  static const large = 18.0;

  /// The figure of a block that leads its page.
  static const figure = 22.0;

  /// The one figure a page is about, such as a balance.
  static const big = 26.0;

  /// The largest figure, such as the month left in the budget.
  static const hero = 32.0;

  /// The lock screen's and the code's digits.
  static const display = 44.0;
}

/// How much larger the phone draws words than the app sets them: 1 at
/// the standard size, about 1.9 for body words at Android's largest.
double textGrowth(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(TextSize.body) / TextSize.body;

/// How large words set at [size] are drawn on this phone.
double drawnSize(BuildContext context, double size) =>
    MediaQuery.textScalerOf(context).scale(size);

/// How much larger the page round [context] is drawn (`PageZoom`): what
/// must keep a size on the glass, such as a key, is that much smaller on
/// the page.
double pageGrowth(BuildContext context) =>
    switch (MediaQuery.textScalerOf(context)) {
      ZoomedText(:final zoom) => zoom,
      _ => 1,
    };

/// How much larger icons are drawn beside words that grew: half as far, so
/// they keep up without pushing the words off their row.
double iconGrowth(BuildContext context) => 1 + (textGrowth(context) - 1) / 2;

/// Whether the phone draws words large, as at 150% and Android's 200%:
/// a row then gives its words more lines, or another layout, rather
/// than cutting a name short to 「飲…」. It goes by all the phone
/// asks for, also the part the page itself grew by ([ZoomedText]); and on a
/// small phone, whose page cannot grow as far, by what is left to the words
/// alone: from a tenth, they outgrow the rows around them.
bool largeText(BuildContext context) =>
    asksLarge(MediaQuery.textScalerOf(context));

/// [largeText] for words drawn by [scaler].
bool asksLarge(TextScaler scaler) {
  double growth(TextScaler scaler) =>
      scaler.scale(TextSize.body) / TextSize.body;
  return scaler is ZoomedText
      ? growth(scaler.whole) > 1.4 || growth(scaler) > 1.1
      : growth(scaler) > 1.4;
}

/// Whether the phone draws words any larger than the app sets them: from
/// then on a name is never cut short to 「飲…」, whatever the layout. A page
/// that grew ([ZoomedText]) is as narrow as a smaller phone's, so what just
/// fits at the standard size no longer does, well before [largeText].
bool grownText(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  final asked = scaler is ZoomedText ? scaler.whole : scaler;
  return asked.scale(TextSize.body) > TextSize.body;
}

/// Whether what stands side by side has too little room there: with
/// [largeText], or on a page that grew ([ZoomedText]) until it is laid out
/// narrower than the smallest phone, 320, as a phone of 360 at 130% is.
/// Fewer then go across, or one goes under the other.
bool crowdedPage(BuildContext context) =>
    largeText(context) || MediaQuery.sizeOf(context).width < 320;

/// What [whole], the phone's own scaler, still asks of the words on a page
/// drawn [zoom] times larger (`PageZoom`). A phone grows large words much
/// less than small ones, an amount hardly at all beside a name twice its
/// size (2026-12-25): they grow at least as an icon does ([iconGrowth]).
final class ZoomedText extends TextScaler {
  const ZoomedText(this.whole, this.zoom);

  final TextScaler whole;
  final double zoom;

  /// The least any words grow on the page: half as much as body text.
  double get _least =>
      1 + max(0, whole.scale(TextSize.body) / TextSize.body / zoom - 1) / 2;

  @override
  double scale(double fontSize) =>
      max(fontSize * _least, whole.scale(fontSize) / zoom);

  @override
  // The framework still asks a scaler for it.
  // ignore: deprecated_member_use
  double get textScaleFactor => max(1, whole.textScaleFactor / zoom);

  @override
  bool operator ==(Object other) =>
      other is ZoomedText && other.whole == whole && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(whole, zoom);
}

/// The lines a field's hint may take: its field's own at the standard
/// sizes; with [grownText], enough for an example such as 貸款名稱，例如房貸
/// to be read whole rather than cut to 「貸款名…」.
int? hintLines(BuildContext context) => grownText(context) ? 4 : null;

/// How far words and figures are shrunk to fit their room, and how tall
/// a line of them is: the one place these ratios are kept, for the
/// widgets that fit words and for the layout checks of the app that hold
/// every screen to them (test/support/layout_checks.dart).
abstract final class FigureScale {
  /// Six tenths: the least words or a figure are drawn at. Below it they
  /// are too small to read, and the layout checks fail a screen.
  static const least = 0.6;

  /// Three quarters: how far a name or a figure shrinks on its line
  /// (`OneLine`), or a unit beside its figure (`AmountFigure`), before
  /// they are laid out otherwise.
  static const beside = 0.75;

  /// Nine tenths: how far a figure shrinks in a card beside another
  /// before the cards go one to a row (`FigureFit`).
  static const card = 0.9;

  /// How tall a line of a figure is, for its size: what a box that
  /// holds one figure at the phone's text size makes room for.
  static const figureLine = 1.4;

  /// How tall a line of words is, for their size.
  static const wordsLine = 1.5;
}

/// The width [words] take on one line in [style], at the phone's text
/// size: to choose a layout that keeps a figure whole. Every caller
/// asks at every text size, 100% too, as `FigureFit`, `AmountFigure` and
/// 記一筆's split bar do: a large book's figures do not fit two to a row
/// even at 100% on a small phone. Each width is laid out once and kept
/// ([_widths]), so a page built again with the same figures, as 總覽 is
/// on every change, measures nothing.
///
/// It is measured as `Text` draws it: in bold where the phone's 粗體文字
/// is on ([MediaQuery.boldTextOf]), and kept by what sets the width
/// alone, so the same words in red and in green are one width.
///
/// [scaler] is for words drawn at a size of their own rather than the
/// phone's (a `Text` given its own `textScaler`, such as a report block's
/// change, `TextScaler.noScaling`); kept apart from the same words scaled.
double wordsWidth(
  BuildContext context,
  String words,
  TextStyle style, {
  TextScaler? scaler,
}) {
  var drawn = DefaultTextStyle.of(context).style.merge(style);
  if (MediaQuery.boldTextOf(context)) {
    drawn = drawn.merge(const TextStyle(fontWeight: FontWeight.bold));
  }
  final key = (
    words,
    _widthOnly(drawn),
    scaler ?? MediaQuery.textScalerOf(context),
    Directionality.of(context),
  );
  final kept = _widths.remove(key);
  if (kept != null) return _widths[key] = kept;
  final painter = TextPainter(
    text: TextSpan(text: words, style: key.$2),
    textDirection: key.$4,
    textScaler: key.$3,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  _laidOut++;
  _watchFonts();
  _widths[key] = width;
  if (_widths.length > _mostKept) _widths.remove(_widths.keys.first);
  return width;
}

/// [style] without what does not change a width, its colours and
/// decoration: [wordsWidth]'s key.
TextStyle _widthOnly(TextStyle style) => style.copyWith(
  color: style.foreground == null ? _anyColor : null,
  backgroundColor: style.background == null ? _anyColor : null,
  decoration: TextDecoration.none,
  decorationColor: _anyColor,
);
const _anyColor = Color(0xFF000000);

/// How many words [wordsWidth] has laid out, not counting those it
/// kept: for a test that a page built again measures nothing again.
@visibleForTesting
int get wordsLaidOut => _laidOut;
int _laidOut = 0;

/// The widths [wordsWidth] has measured, the latest last; the oldest
/// is let go past [_mostKept]. Let go too when the fonts change, as
/// when the app's own load, since the same words then take another
/// width.
final _widths = <(String, TextStyle, TextScaler, TextDirection), double>{};
const _mostKept = 256;
var _watching = false;

void _watchFonts() {
  if (_watching) return;
  _watching = true;
  PaintingBinding.instance.systemFonts.addListener(_widths.clear);
}
