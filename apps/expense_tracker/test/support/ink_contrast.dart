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

/// The opaque colour painted nearest behind [element]; null when none
/// is found up to the root.
Color? groundOf(Element element) {
  Color? found;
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
    if (c != null && c.a > 0.99) {
      found = c;
      return false;
    }
    return true;
  });
  return found;
}

/// Every piece of text on screen whose own colour and ground are known,
/// a [TextSpan] of its own colour apart from the rest of its paragraph.
/// Text drawn see-through, as a fading hint, is left out.
List<Ink> inksOf(WidgetTester tester, {String? words}) {
  final found = <Ink>[];
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject;
    if (paragraph is! RenderParagraph || !paragraph.attached) continue;
    final ground = groundOf(element);
    if (ground == null) continue;
    void visit(InlineSpan span, TextStyle? inherited) {
      final style = inherited?.merge(span.style) ?? span.style;
      if (span is TextSpan) {
        final text = span.text?.trim() ?? '';
        final ink = style?.color;
        if (text.isNotEmpty &&
            ink != null &&
            ink.a > 0.99 &&
            (words == null || text == words)) {
          found.add((
            words: text,
            ink: ink,
            ground: ground,
            size: style?.fontSize ?? 14,
            bold: (style?.fontWeight?.value ?? 400) >= 700,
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

/// The ratio [ink] needs: 3:1 for large text (18 sp, or 14 sp bold), and
/// 4.5:1 for the rest, as the guideline asks.
double needed(Ink ink) =>
    ink.size >= 18 || (ink.bold && ink.size >= 14) ? 3.0 : 4.5;

/// The labels of the nodes a pixel check's [reason] names that are not
/// explained by the tree: none of their words is found drawn, or one of
/// them falls short of [needed] against its own ground. A node whose
/// words all read well failed only for what else its rect holds.
List<String> pixelOnly(WidgetTester tester, String reason) {
  final inks = inksOf(tester);
  bool explained(String label) {
    final mine = [
      for (final ink in inks)
        if (label.contains(ink.words)) ink,
    ];
    return mine.isNotEmpty &&
        mine.every((i) => contrast(i.ink, i.ground) >= needed(i));
  }

  final labels = [
    for (final m in RegExp(r'label: "([^"]*)"').allMatches(reason)) m.group(1)!,
  ];
  // A failure with no node named is never explained away.
  if (labels.isEmpty) return ['(no node named)'];
  return [
    for (final label in labels)
      if (!explained(label)) '「$label」',
  ];
}
