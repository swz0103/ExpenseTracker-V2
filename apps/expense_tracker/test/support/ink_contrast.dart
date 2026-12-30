import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Words on their grounds, measured: each piece of text's own colour, as
/// see-through as it is drawn, against the colour most of its rect was
/// painted in. Not Android's textContrastGuideline, which passes over what
/// it cannot tell the size of: every word of a card read out as one, and
/// of a control that waits; and which samples a semantics node's whole
/// rect, where a coloured icon can read as low ink.

/// The relative luminance of [c] (WCAG 2).
double luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// The contrast ratio of [a] and [b] (WCAG 2), from 1 to 21.
double contrast(Color a, Color b) {
  final x = luminance(a), y = luminance(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// One piece of text drawn: its words, colour, ground and size in dp.
typedef Ink = ({String words, Color ink, Color ground, double size, bool bold});

/// How large each logical pixel is measured: twice, so the strokes of the
/// smallest words reach their own colour.
const _scale = 2.0;

/// Every piece of text to be seen on screen, or those reading [words]: a
/// [TextSpan] of its own colour apart from the rest of its paragraph, and
/// what is typed in a field.
Future<List<Ink>> inksOf(WidgetTester tester, {String? words}) async {
  final found = <Ink>[];
  for (final view in tester.binding.renderViews) {
    final painted = await _Painted.of(tester, view);
    void visit(RenderObject box) {
      final text = switch (box) {
        RenderParagraph(:final text) => text,
        RenderEditable(:final text) => text,
        _ => null,
      };
      if (box is RenderBox && box.attached && box.hasSize && text != null) {
        found.addAll(painted.inksIn(box, text));
      }
      box.visitChildren(visit);
    }

    visit(view);
  }
  return [
    for (final ink in found)
      if (words == null || ink.words == words) ink,
  ];
}

/// A screen as it was painted.
final class _Painted {
  _Painted(this._tester, this._view, this._pixels, this._width, this._height);

  static Future<_Painted> of(WidgetTester tester, RenderView view) async {
    late ByteData pixels;
    late int width, height;
    await tester.binding.runAsync(() async {
      final layer = view.debugLayer! as OffsetLayer;
      final image = await layer.toImage(
        view.paintBounds,
        pixelRatio: _scale / view.flutterView.devicePixelRatio,
      );
      pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      (width, height) = (image.width, image.height);
      image.dispose();
    });
    return _Painted(tester, view, pixels, width, height);
  }

  final WidgetTester _tester;
  final RenderView _view;
  final ByteData _pixels;
  final int _width;
  final int _height;

  /// The pieces of [text], drawn by [box], that are to be seen.
  List<Ink> inksIn(RenderBox box, InlineSpan text) {
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final seen = _coloursIn(rect);
    if (seen.isEmpty) return const [];
    final (:met, :open) = _hit(box, rect.center);
    final opacity = _opacityOf(box);
    final scale = rect.height / math.max(1, box.size.height);
    final inks = <Ink>[];
    void visit(InlineSpan span, TextStyle? inherited) {
      final style = inherited?.merge(span.style) ?? span.style;
      if (span is! TextSpan) return;
      final words = span.text?.trim() ?? '';
      final colour = style?.color;
      final strength = (colour?.a ?? 0) * opacity;
      if (words.isNotEmpty && colour != null && strength > _gone) {
        final ground = _groundFor(colour, seen);
        final ink = Color.alphaBlend(
          colour.withValues(alpha: strength),
          ground,
        );
        if (met || open && seen.keys.any((c) => _near(Color(c), ink))) {
          inks.add((
            words: words,
            ink: ink,
            ground: ground,
            size: (style?.fontSize ?? 14) * scale,
            bold: (style?.fontWeight?.value ?? 400) >= 700,
          ));
        }
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, style);
      }
    }

    visit(text, null);
    return inks;
  }

  /// How many pixels of [rect] are painted in each colour.
  Map<int, int> _coloursIn(Rect rect) {
    final seen = <int, int>{};
    final left = math.max(0, (rect.left * _scale).floor());
    final right = math.min(_width, (rect.right * _scale).ceil());
    final top = math.max(0, (rect.top * _scale).floor());
    final bottom = math.min(_height, (rect.bottom * _scale).ceil());
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final rgba = _pixels.getUint32((y * _width + x) * 4);
        final argb = 0xFF000000 | rgba >> 8;
        seen[argb] = (seen[argb] ?? 0) + 1;
      }
    }
    return seen;
  }

  /// The colour most of [seen] is, but for the words' own [colour].
  static Color _groundFor(Color colour, Map<int, int> seen) {
    var ground = 0, most = 0;
    for (final MapEntry(key: c, value: count) in seen.entries) {
      if (count > most && !_near(Color(c), colour)) (ground, most) = (c, count);
    }
    // Words in the colour of their ground cannot be told from it at all.
    return most == 0 ? colour : Color(ground);
  }

  static bool _near(Color a, Color b) =>
      (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs() < 6 / 255;

  /// Whether a finger at [at] would meet [box] (met): nothing lies over
  /// it. Or (open) whether it meets something of the same page, as with a
  /// field's hint and words that let touches through, which may still lie
  /// under what it met; never of a sheet or panel over the page, nor when
  /// [box] is scrolled out of its list.
  ({bool met, bool open}) _hit(RenderBox box, Offset at) {
    final hit = HitTestResult();
    _tester.binding.hitTestInView(hit, at, _view.flutterView.viewId);
    if (hit.path.any((entry) => entry.target == box)) {
      return (met: true, open: true);
    }
    final met = {
      for (
        RenderObject? up = [
          for (final entry in hit.path)
            if (entry.target case final RenderObject target) target,
        ].first;
        up != null;
        up = up.parent
      )
        up,
    };
    var shared = false;
    for (RenderObject? up = box; up != null; up = up.parent) {
      if (up is RenderAbstractViewport && up is RenderBox) {
        final list = up as RenderBox;
        final area = list.localToGlobal(Offset.zero) & list.size;
        if (!area.contains(at)) return (met: false, open: false);
      }
      if (shared || !met.contains(up)) continue;
      shared = true;
      // The overlay itself: each page and sheet is a child of its own.
      if ('${up.runtimeType}' == '_RenderTheater') {
        return (met: false, open: false);
      }
    }
    return (met: false, open: shared);
  }

  /// Drawn weaker than this, words are not shown: a hint faded out as its
  /// field is typed in.
  static const _gone = 0.02;

  /// How much of itself [box] is drawn with, by every fade it is in.
  static double _opacityOf(RenderObject box) {
    var opacity = 1.0;
    for (RenderObject? at = box; at != null; at = at.parent) {
      opacity *= switch (at) {
        RenderOpacity(:final opacity) => opacity,
        RenderAnimatedOpacityMixin(:final opacity) => opacity.value,
        _ => 1,
      };
    }
    return opacity;
  }
}

/// The ratio [ink] needs (WCAG 2, 1.4.3): 3:1 for large text, which is 24
/// dp, or 18.66 dp in bold, and 4.5:1 for the rest.
double needed(Ink ink) =>
    ink.size >= 24 || (ink.bold && ink.size >= 18.66) ? 3.0 : 4.5;

/// The words on screen that fall short of [needed], each once, with how
/// far they read.
Future<List<String>> faintWords(WidgetTester tester) async => {
  for (final ink in await inksOf(tester))
    if (contrast(ink.ink, ink.ground) < needed(ink) - 0.005)
      '「${ink.words}」 '
          '${contrast(ink.ink, ink.ground).toStringAsFixed(2)}:1 at '
          '${ink.size.toStringAsFixed(1)} dp',
}.toList();
