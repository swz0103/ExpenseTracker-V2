import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../type.dart';

/// Words of a row, such as a name or the line of details under it: on
/// `lines` lines, cut short with an ellipsis past them, at the standard
/// sizes; whole, on as many lines as they take, with [grownText], where a
/// name cut to 「飲…」 is a guess. A figure or a date among
/// them, such as 177,641, −NT$1,250 or 2025/3/12, is never broken: it
/// goes onto a line of its own, and the words shrink until it fits there
/// ([Unbroken]).
class WholeText extends Text {
  const WholeText(
    super.data, {
    super.key,
    super.style,
    super.textAlign,
    int lines = 1,
    super.semanticsLabel,
  }) : super(maxLines: lines, overflow: TextOverflow.ellipsis);

  @override
  Widget build(BuildContext context) {
    // At the standard sizes, a plain Text built in place: one widget, not
    // a second within it, as a row's words are many on 總覽 and are built
    // again on every change there (test/perf/rebuild_gate_test), and
    // nothing is measured (test/perf/save_frame_gate_test).
    if (!grownText(context)) return super.build(context);
    final runs = Unbroken.runs(data!);
    // Its limits set, not left to a DefaultTextStyle above that may cut
    // it to one line again.
    final words = Text(
      Unbroken.joined(data!, runs),
      style: style,
      textAlign: textAlign,
      semanticsLabel: semanticsLabel ?? Unbroken.spoken(data!, runs),
      softWrap: true,
      overflow: TextOverflow.visible,
      maxLines: _noLimit,
    ).build(context);
    // A name of one line a little too long for it is drawn a little
    // smaller, before it goes onto a second.
    final least = maxLines == 1 && !largeText(context)
        ? _leastOn(context, FigureScale.beside)
        : 1.0;
    if (runs.isEmpty && least == 1) return words;
    return _Fit(
      alignment: _start(textAlign, Directionality.of(context)),
      least: least,
      unbroken: true,
      child: words,
    );
  }
}

/// How far words that may shrink to [least] do on this page: on one that
/// grew, to no smaller than on one that did not, and never below
/// [FigureScale.least].
double _leastOn(BuildContext context, double least) =>
    math.max(math.min(least, FigureScale.least), least / pageGrowth(context));

/// A sentence standing alone, such as why a page is empty or what went
/// wrong: in the middle while it fits on one line, its lines from the left
/// once it takes more (2026-12-25), as those of a paragraph are read.
class Sentence extends StatelessWidget {
  const Sentence(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) =>
      Align(heightFactor: 1, child: Text(text, style: style));
}

/// [child], words that wrap as they will, such as a line of figures in a
/// [Wrap] or a sentence with an amount in it; with [grownText], a figure
/// or a date among them is never broken ([Unbroken]): it goes onto a line
/// of its own, and the words shrink until it fits there. At the standard
/// sizes [child] as it is: nothing is measured.
class KeepFigures extends StatelessWidget {
  const KeepFigures({super.key, this.textAlign, required this.child});

  /// Where the words sit when they are narrower than their room.
  final TextAlign? textAlign;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!grownText(context)) return child;
    return _Fit(
      alignment: _start(textAlign, Directionality.of(context)),
      least: 1,
      unbroken: true,
      child: child,
    );
  }
}

/// The most lines words take with large text: as many as they need. Not
/// null, which [Text] reads as the limit of a [DefaultTextStyle] above,
/// such as an app bar's one line.
const _noLimit = 1 << 20;

Alignment _start(TextAlign? align, TextDirection direction) {
  final rtl = direction == TextDirection.rtl;
  return switch (align) {
    TextAlign.center => Alignment.topCenter,
    TextAlign.right => Alignment.topRight,
    TextAlign.left => Alignment.topLeft,
    TextAlign.end => rtl ? Alignment.topLeft : Alignment.topRight,
    _ => rtl ? Alignment.topRight : Alignment.topLeft,
  };
}

/// The runs of words never broken across lines: a figure with its sign
/// and currency, such as −1,250, +52,000, 52.5%, NT$1,250 or
/// USD 1,250.00, and a date or a time, such as 2025/3/12 or 3/15. Half of
/// 52,000 on each line reads as two numbers, and 20 above 25/3/12 as a
/// year of 25. Found only with [grownText]: at the standard
/// sizes words stay on their one line and nothing is measured.
///
/// A run is as wide as the line breaker's own unit around the figure:
/// what it never breaks from the figure, such as an opening bracket, a
/// currency sign or a letter before it, (−1,250,000）, 「1,250」, ¥1,250,
/// £1,250, #12 or x3, and a closing bracket or a letter after it, is part
/// of the run. Measured narrower than that unit, the figure's room is too
/// small, and the line breaker breaks it inside its digits.
/// Measured wider, as a whole web address before its 12345 once was, the
/// words around it shrink for nothing: a run stops
/// where the line breaker may break.
abstract final class Unbroken {
  static final _run = RegExp(
    r'(?:[A-Z]{2,3}\$?[  ]?|\$)?[+\-−]?(?:[A-Z]{2,3}\$?[  ]?|\$)?'
    // A date written with hyphens, such as 2026-10-01, is one run: the
    // line breaker keeps it whole, and its - is not a sign.
    r'\d(?:[\d,.:/]|-(?=\d))*%?',
  );

  /// Whether the line breaker never breaks between [c] and [next] after
  /// it (Unicode line breaking, UAX #14), for the characters found around
  /// a figure: a letter or a digit before a figure or a letter, as in x3,
  /// #12 or A1B2; an opening bracket, a quotation mark or a currency sign
  /// before them, as in (1,250, 「1,250 or ¥1,250; a sign, a - or a : just
  /// before a digit, as in 5%3, -99 or :15; and anything but a space
  /// before a closing bracket or one of those marks. Not after a /, as in
  /// https://shop.example.com/orders/12345, nor after a - before a letter,
  /// as in Costco-Taichung-Store2, where the line breaker may break; nor
  /// after a space, a Chinese character or Chinese punctuation that ends
  /// a phrase, such as ：or ，.
  static bool _glued(int c, int next) {
    final before = _kind(c);
    if (before == _Kind.space) return false;
    if (before == _Kind.open || before == _Kind.quote) return true;
    return switch (_kind(next)) {
      _Kind.digit => !const {
        _Kind.other,
        _Kind.mark,
        _Kind.slash,
      }.contains(before),
      _Kind.letter => const {
        _Kind.letter,
        _Kind.digit,
        _Kind.sign,
        _Kind.infix,
        _Kind.close,
      }.contains(before),
      _Kind.open => const {
        _Kind.letter,
        _Kind.digit,
        _Kind.sign,
      }.contains(before),
      _Kind.sign => const {
        _Kind.letter,
        _Kind.digit,
        _Kind.close,
      }.contains(before),
      _Kind.close ||
      _Kind.mark ||
      _Kind.quote ||
      _Kind.infix ||
      _Kind.slash ||
      _Kind.hyphen => true,
      _Kind.space || _Kind.other => false,
    };
  }

  /// The line-breaking class of [c], as far as [_glued] tells them apart.
  /// Past ASCII, a Chinese, Japanese or Korean character or one of their
  /// marks, full width ones among them, is one the line breaker breaks
  /// around (ID); any other it treats as a letter (AL), as it does ▲, ·,
  /// •, →, № or é before a figure: 「▲2,717,000」 and 「飲食·1,250,000」
  /// broke inside the figure when the mark was taken for a Chinese
  /// character, as did 「午餐＄1,250,000」 when ＄ was.
  static _Kind _kind(int c) {
    if (c >= 0x30 && c <= 0x39) return _Kind.digit;
    if (c <= 0x20 || c == 0x3000) return _Kind.space;
    if (c >= 0x7F) {
      return _wide[c] ?? (_eastAsian(c) ? _Kind.other : _Kind.letter);
    }
    return _ascii[c] ?? _Kind.letter;
  }

  /// Whether [c] is in a block of Chinese, Japanese or Korean characters,
  /// their marks or their full width forms, or half of a pair beyond the
  /// first 65,536 (an emoji, a rarer character).
  static bool _eastAsian(int c) =>
      (c >= 0x1100 && c <= 0x11FF) ||
      (c >= 0x2E80 && c <= 0xA4CF) ||
      (c >= 0xAC00 && c <= 0xDFFF) ||
      (c >= 0xF900 && c <= 0xFAFF) ||
      (c >= 0xFE30 && c <= 0xFE4F) ||
      (c >= 0xFF00 && c <= 0xFFEF);

  static const _ascii = {
    0x28: _Kind.open, 0x5B: _Kind.open, 0x7B: _Kind.open, // ( [ {
    0x29: _Kind.close, 0x5D: _Kind.close, 0x7D: _Kind.close, // ) ] }
    0x21: _Kind.mark, 0x3F: _Kind.mark, 0x7C: _Kind.mark, // ! ? |
    0x22: _Kind.quote, 0x27: _Kind.quote, // " '
    0x24: _Kind.sign, 0x2B: _Kind.sign, 0x5C: _Kind.sign, 0x25: _Kind.sign,
    0x2C: _Kind.infix, 0x2E: _Kind.infix, 0x3A: _Kind.infix, // , . :
    0x3B: _Kind.infix, // ;
    0x2F: _Kind.slash, // /
    0x2D: _Kind.hyphen, // -
  };

  static final _wide = {
    for (final c in '（「『【〔［｛〈《'.codeUnits) c: _Kind.open,
    // Full width ＄ ￥ ￡ ￦ too (PR); not ＋ or －, which it breaks after.
    for (final c in '¥£€₩₹−＄￥￡￦'.codeUnits) c: _Kind.sign,
    // A space that does not break (GL), as in ▲ 22,500: never broken
    // from what is on either side.
    for (final c in '\u00A0\u202F\u2060'.codeUnits) c: _Kind.quote,
    // A dash or an ellipsis, broken after (B2, BA, IN).
    for (final c in '–—…'.codeUnits) c: _Kind.mark,
  };

  /// What the line breaker never breaks from a figure before it: a
  /// closing bracket, or a letter of the Latin alphabet, as in 250ml.
  static bool _gluedAfter(int c) =>
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      ')]}）」』】〕］｝〉》'.codeUnits.contains(c);

  /// Where [words] hold a run never to be broken.
  static List<TextRange> runs(String words) {
    final found = <TextRange>[];
    var last = 0;
    for (final match in _run.allMatches(words)) {
      // Back no further than the run before: reaching it, this one runs
      // on from it (below), so a long token such as A1B2… is walked once,
      // not back to its start for each figure in it.
      var start = match.start;
      while (start > last &&
          _glued(words.codeUnitAt(start - 1), words.codeUnitAt(start))) {
        start--;
      }
      var end = match.end;
      while (end < words.length && _gluedAfter(words.codeUnitAt(end))) {
        end++;
      }
      // A sentence's full stop or a list's comma after a figure.
      while (end > match.start + 1 && ',.:/'.contains(words[end - 1])) {
        end--;
      }
      // Run on from the one before, with nothing between them that the
      // line breaker breaks at, as in 1,250x3 or A1B2.
      if (start <= last && found.isNotEmpty) {
        start = math.min(start, found.removeLast().start);
        end = math.max(end, last);
      }
      last = end;
      found.add(TextRange(start: start, end: end));
    }
    return found;
  }

  /// [words] with each space inside a run, as in USD 1,250, one that
  /// does not break the line; as long as [words], so [runs] still holds.
  ///
  /// The drawn text then holds U+00A0 where the space was: a screen
  /// reader is given the words as typed ([spoken]), but text copied from
  /// a SelectionArea would hold the U+00A0, so no screen lets a figure be
  /// selected (test/rules/design_rules_test.dart). A test that finds such
  /// a figure by its drawn text with large text writes the U+00A0, as
  /// `find.text('USD 1,250.00')`, or finds it by what is read out,
  /// `find.bySemanticsLabel('USD 1,250.00')`.
  static String joined(String words, List<TextRange> runs) {
    if (!runs.any((r) => r.textInside(words).contains(' '))) return words;
    final out = StringBuffer();
    var at = 0;
    for (final r in runs) {
      out
        ..write(words.substring(at, r.start))
        ..write(r.textInside(words).replaceAll(' ', ' '));
      at = r.end;
    }
    out.write(words.substring(at));
    return out.toString();
  }

  /// What a screen reader says for [words]: the words themselves, as
  /// typed, where [joined] changed a space; else null, for the text.
  static String? spoken(String words, List<TextRange> runs) =>
      joined(words, runs) == words ? null : words;
}

/// Words that stay on one line, never broken onto a second, which reads
/// badly and makes a block taller than the ones beside it: shrunk to fit
/// their room down to [least] of their size, and past that cut short with
/// an ellipsis, so they are never too small to read. With [grownText],
/// past [least] they go onto more lines instead: a name cut to 「飲…」
/// is a guess; and on a page that grew they may shrink that much further,
/// to no smaller than on a page that did not. A figure or a date among them is never broken
/// ([Unbroken]): it goes onto a line of its own, and shrinks until it
/// fits there; a bare figure, such as −1,390 or 52.5%, stays on its line.
class OneLine extends StatelessWidget {
  const OneLine(
    this.text, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.alignment = AlignmentDirectional.centerStart,
    this.least = FigureScale.beside,
    this.whole = false,
    this.semanticsLabel,
  });

  final String text;
  final TextStyle? style;

  /// Holds the line to one height whatever fonts the words are drawn
  /// from, for a line that lines up with one beside it.
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final AlignmentGeometry alignment;
  final double least;

  /// Whether words too long to shrink go onto more lines at every text
  /// size, never cut short: for a line that says what a panel does.
  final bool whole;

  /// What a screen reader says in place of [text], such as an amount
  /// with its direction in words.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final alignment = this.alignment.resolve(Directionality.of(context));
    if (!whole && !grownText(context)) {
      return _Fit(
        alignment: alignment,
        least: least,
        child: Text(
          text,
          semanticsLabel: semanticsLabel,
          style: style,
          strutStyle: strutStyle,
          textAlign: textAlign,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    final runs = Unbroken.runs(text);
    return _Fit(
      alignment: alignment,
      least: largeText(context) ? least : _leastOn(context, least),
      unbroken: true,
      child: Text(
        Unbroken.joined(text, runs),
        semanticsLabel: semanticsLabel ?? Unbroken.spoken(text, runs),
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        maxLines: _noLimit,
        softWrap: true,
        overflow: TextOverflow.visible,
      ),
    );
  }
}

class _Fit extends SingleChildRenderObjectWidget {
  const _Fit({
    required this.alignment,
    required this.least,
    this.unbroken = false,
    super.child,
  });

  final Alignment alignment;
  final double least;

  /// Whether a figure or a date is kept on one line ([Unbroken]).
  final bool unbroken;

  @override
  _RenderFit createRenderObject(BuildContext context) =>
      _RenderFit(alignment, least, unbroken);

  @override
  void updateRenderObject(BuildContext context, _RenderFit box) {
    box
      ..alignment = alignment
      ..least = least
      ..unbroken = unbroken;
  }
}

/// Lays the words out at their full width; when that is wider than the
/// room, scales them down to fit, or, below [least], lays them out in the
/// room: to end in an ellipsis, or on more lines with large text. With
/// [unbroken], the words are scaled down until the widest figure or date
/// among them fits the room, down to six tenths, and laid out on lines
/// that much wider.
class _RenderFit extends RenderProxyBox {
  _RenderFit(this._alignment, this._least, this._unbroken);

  /// The least a figure or a date is scaled to keep it on one line: as
  /// the layout checks of the app hold every screen to
  /// (test/support/layout_checks.dart).
  static const _floor = FigureScale.least;

  Alignment _alignment;
  set alignment(Alignment value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  double _least;
  set least(double value) {
    if (value == _least) return;
    _least = value;
    markNeedsLayout();
  }

  bool _unbroken;
  set unbroken(bool value) {
    if (value == _unbroken) return;
    _unbroken = value;
    markNeedsLayout();
  }

  double _scale = 1;
  Offset _shift = Offset.zero;

  /// The words and text size [_widest] was measured for.
  (InlineSpan, TextScaler)? _measured;
  double _widest = 0;

  /// The width the widest figure or date takes, unscaled; measured once
  /// for each text and text size, and only with [_unbroken], which is
  /// large text: at the standard sizes nothing is measured.
  double _widestRun() {
    if (!_unbroken) return 0;
    RenderObject? box = child;
    while (box is RenderObjectWithChildMixin<RenderBox> &&
        box is! RenderParagraph) {
      box = box.child;
    }
    if (box is! RenderParagraph) return 0;
    final key = (box.text, box.textScaler);
    if (_measured == key) return _widest;
    final plain = box.text.toPlainText();
    final runs = Unbroken.runs(plain);
    if (runs.isEmpty) {
      _measured = key;
      return _widest = 0;
    }
    final painter = TextPainter(
      text: box.text,
      textDirection: box.textDirection,
      textScaler: box.textScaler,
      locale: box.locale,
    )..layout();
    var widest = 0.0;
    for (final run in runs) {
      var left = double.infinity;
      var right = double.negativeInfinity;
      for (final b in painter.getBoxesForSelection(
        TextSelection(baseOffset: run.start, extentOffset: run.end),
      )) {
        left = math.min(left, b.left);
        right = math.max(right, b.right);
      }
      if (right > left) widest = math.max(widest, right - left);
    }
    painter.dispose();
    _measured = key;
    return _widest = widest;
  }

  /// How far the words are scaled in [room], and the width they are
  /// laid out in before that.
  (double, double) _plan(double room) {
    final child = this.child!;
    final natural = child.getMaxIntrinsicWidth(double.infinity);
    if (!room.isFinite || natural <= room) return (1, room);
    if (room / natural >= _least) return (room / natural, double.infinity);
    final widest = _widestRun();
    if (widest <= room) return (1, room);
    // Never below [_floor], too small to read: past
    // it, a run wider than the room is broken where the line breaker
    // breaks it, as a word wider than its line is.
    final scale = math.max(room / widest, _floor);
    return (scale, room / scale);
  }

  @override
  void performLayout() {
    final child = this.child!;
    final (scale, width) = _plan(constraints.maxWidth);
    _scale = scale;
    child.layout(
      BoxConstraints(maxWidth: width, maxHeight: constraints.maxHeight / scale),
      parentUsesSize: true,
    );
    size = constraints.constrain(child.size * scale);
    final drawn = child.size * _scale;
    _shift = _alignment.alongOffset(
      Offset(
        math.max(0, size.width - drawn.width),
        math.max(0, size.height - drawn.height),
      ),
    );
  }

  Matrix4 get _transform =>
      Matrix4.translationValues(_shift.dx, _shift.dy, 0)
        ..scaleByDouble(_scale, _scale, 1, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_scale == 1) {
      context.paintChild(child, offset + _shift);
    } else {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform,
        (context, offset) => context.paintChild(child, offset),
        oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
      );
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child!.hitTest(result, position: position),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => _heightAt(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _heightAt(width);

  /// How tall the words are laid out [width] wide: one line, shrunk to
  /// fit or not, or the lines they take past [least].
  double _heightAt(double width) {
    final child = this.child;
    if (child == null) return 0;
    final (scale, laid) = _plan(width);
    final at = laid.isFinite
        ? laid
        : child.getMaxIntrinsicWidth(double.infinity);
    return child.getMaxIntrinsicHeight(at) * scale;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child!;
    final (scale, width) = _plan(constraints.maxWidth);
    final laid = child.getDryLayout(
      BoxConstraints(maxWidth: width, maxHeight: constraints.maxHeight / scale),
    );
    return constraints.constrain(laid * scale);
  }
}

/// The classes of Unicode line breaking that [Unbroken] tells apart: a
/// letter or a mark the line breaker treats as one (AL), a digit (NU), an
/// opening bracket (OP), a closing bracket (CL, CP), a ! ? or | (EX, BA),
/// a quotation mark (QU), a currency or a sign (PR, PO), a , . : or ;
/// (IS), a / (SY), a - (HY), a space, and any other character.
enum _Kind {
  letter,
  digit,
  open,
  close,
  mark,
  quote,
  sign,
  infix,
  slash,
  hyphen,
  space,
  other,
}
