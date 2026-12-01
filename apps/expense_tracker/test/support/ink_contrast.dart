import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Words on their grounds, measured from the widget tree rather than the
/// pixels (review 68 #4): each piece of text's own colour against the
/// nearest opaque colour painted behind it. Android's
/// textContrastGuideline samples the semantics node's whole rect, so a
/// tile's coloured icon, a clipped glyph or a short dash can read as low
/// contrast when the words themselves are not.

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

/// One piece of text drawn: its words, colour, ground and size.
typedef Ink = ({String words, Color ink, Color ground, double size, bool bold});

/// The colour painted behind [element]: the nearest opaque colour with
/// every see-through tint between it and the text laid over it, as they
/// are painted (review 76, 8); null when no opaque colour is found up to
/// the root.
Color? groundOf(Element element) {
  Color? found;
  final tints = <Color>[];
  element.visitAncestorElements((a) {
    final w = a.widget;
    Color? c;
    if (w is DecoratedBox && w.decoration is BoxDecoration) {
      c = (w.decoration as BoxDecoration).color;
    } else if (w is Container) {
      c =
          w.color ??
          (w.decoration is BoxDecoration
              ? (w.decoration as BoxDecoration).color
              : null);
    } else if (w is ColoredBox) {
      c = w.color;
    } else if (w is Material && w.type != MaterialType.transparency) {
      c = w.color ?? Theme.of(a).colorScheme.surface;
    } else if (w is Scaffold) {
      c = w.backgroundColor ?? Theme.of(a).scaffoldBackgroundColor;
    }
    if (c == null || c.a == 0) return true;
    if (c.a > 0.99) {
      found = c;
      return false;
    }
    tints.add(c);
    return true;
  });
  var ground = found;
  if (ground == null) return null;
  for (final tint in tints.reversed) {
    ground = Color.alphaBlend(tint, ground!);
  }
  return ground;
}

/// One piece of text on screen and where: its [ink] when its own colour
/// and ground are known, null when it is skipped (drawn see-through, or
/// over no opaque ground), which then explains nothing.
typedef _Piece = ({String words, Ink? ink, Rect rect});

List<_Piece> _pieces(WidgetTester tester) {
  final found = <_Piece>[];
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject;
    if (paragraph is! RenderParagraph || !paragraph.attached) continue;
    final ground = groundOf(element);
    final rect = paragraph.localToGlobal(Offset.zero) & paragraph.size;
    void visit(InlineSpan span, TextStyle? inherited) {
      final style = inherited?.merge(span.style) ?? span.style;
      if (span is TextSpan) {
        final text = span.text?.trim() ?? '';
        final ink = style?.color;
        if (text.isNotEmpty) {
          found.add((
            words: text,
            rect: rect,
            ink: ink == null || ink.a <= 0.99 || ground == null
                ? null
                : (
                    words: text,
                    ink: ink,
                    ground: ground,
                    size: style?.fontSize ?? 14,
                    bold: (style?.fontWeight?.value ?? 400) >= 700,
                  ),
          ));
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          visit(child, style);
        }
      }
    }

    visit(paragraph.text, null);
  }
  return found;
}

/// Every piece of text on screen whose own colour and ground are known,
/// a [TextSpan] of its own colour apart from the rest of its paragraph.
/// Text drawn see-through, as a fading hint, is left out.
List<Ink> inksOf(WidgetTester tester, {String? words}) => [
  for (final piece in _pieces(tester))
    if (piece.ink case final ink? when words == null || ink.words == words) ink,
];

/// The ratio [ink] needs: 3:1 for large text (18 sp, or 14 sp bold), and
/// 4.5:1 for the rest, as the guideline asks.
double needed(Ink ink) =>
    ink.size >= 18 || (ink.bold && ink.size >= 14) ? 3.0 : 4.5;

/// The labels of the nodes a pixel check's [reason] names that are not
/// explained by the tree: no words are found drawn inside the node's
/// rect on screen, or some drawn there are skipped (see-through, or over
/// no opaque ground) or fall short of [needed] against their own ground
/// (review 76, 8: by place, not by words, so another node's words never
/// stand in). A node whose words all read well failed only for what else
/// its rect holds.
List<String> pixelOnly(WidgetTester tester, String reason) {
  final pieces = _pieces(tester);
  bool explained(Rect node) {
    final mine = [
      for (final piece in pieces)
        if (piece.rect.overlaps(node.deflate(0.5))) piece,
    ];
    return mine.isNotEmpty &&
        mine.every(
          (p) =>
              p.ink != null &&
              contrast(p.ink!.ink, p.ink!.ground) >= needed(p.ink!),
        );
  }

  final labels = [
    for (final m in RegExp(r'label: "([^"]*)"').allMatches(reason)) m.group(1)!,
  ];
  // A failure with no node named is never explained away.
  if (labels.isEmpty) return ['(no node named)'];
  final rects = _nodeRects(tester);
  return [
    for (final label in labels)
      if (!(rects[label] ?? const <Rect>[]).any(explained)) '「$label」',
  ];
}

/// The rect on screen, in logical pixels, of each semantics node, by its
/// label.
Map<String, List<Rect>> _nodeRects(WidgetTester tester) {
  final found = <String, List<Rect>>{};
  void visit(SemanticsNode node) {
    if (node.label.isNotEmpty) {
      var rect = node.rect;
      for (SemanticsNode? n = node; n?.parent != null; n = n!.parent) {
        if (n!.transform case final t?)
          rect = MatrixUtils.transformRect(t, rect);
      }
      (found[node.label] ??= []).add(rect);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return found;
}
