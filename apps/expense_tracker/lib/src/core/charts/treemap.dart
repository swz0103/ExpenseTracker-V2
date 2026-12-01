import 'dart:math';

import 'package:flutter/material.dart';

import 'package:design/components/colours.dart';
import 'package:design/paint.dart';
import 'package:design/theme.dart';
import 'package:design/shape.dart';

/// Splits [bounds] into one rectangle per value, topics in proportion and
/// as close to square as the values allow (the squarified layout of
/// Bruls, Huizing and van Wijk). [values] should be largest first.
List<Rect> treemapLayout(List<int> values, Rect bounds) {
  final total = values.fold(0, (sum, v) => sum + max(0, v));
  if (total <= 0 || bounds.isEmpty) {
    return List.filled(values.length, Rect.zero);
  }
  final scale = bounds.width * bounds.height / total;
  final topics = [for (final v in values) max(0, v) * scale];
  final rects = <Rect>[];
  var rest = bounds;
  var start = 0;
  while (start < topics.length) {
    final side = min(rest.width, rest.height);
    var end = start + 1;
    var best = _worst(topics.sublist(start, end), side);
    while (end < topics.length) {
      final next = _worst(topics.sublist(start, end + 1), side);
      if (next > best) break;
      best = next;
      end++;
    }
    final row = topics.sublist(start, end);
    final rowArea = row.fold(0.0, (sum, a) => sum + a);
    if (rest.width >= rest.height) {
      final width = rest.height == 0 ? 0.0 : rowArea / rest.height;
      var top = rest.top;
      for (final area in row) {
        final height = width == 0 ? 0.0 : area / width;
        rects.add(Rect.fromLTWH(rest.left, top, width, height));
        top += height;
      }
      rest = Rect.fromLTRB(
        rest.left + width,
        rest.top,
        rest.right,
        rest.bottom,
      );
    } else {
      final height = rest.width == 0 ? 0.0 : rowArea / rest.width;
      var left = rest.left;
      for (final area in row) {
        final width = height == 0 ? 0.0 : area / height;
        rects.add(Rect.fromLTWH(left, rest.top, width, height));
        left += width;
      }
      rest = Rect.fromLTRB(
        rest.left,
        rest.top + height,
        rest.right,
        rest.bottom,
      );
    }
    start = end;
  }
  return rects;
}

double _worst(List<double> topics, double side) {
  final sum = topics.fold(0.0, (s, a) => s + a);
  final smallest = topics.reduce(min);
  if (sum <= 0 || side <= 0 || smallest <= 0) return double.infinity;
  final largest = topics.reduce(max);
  final sideSquared = side * side;
  final sumSquared = sum * sum;
  return max(
    sideSquared * largest / sumSquared,
    sumSquared / (sideSquared * smallest),
  );
}

/// Tile sizes for [Treemap]: the order of amounts is kept but small ones
/// are lifted, `1 + log2(amount / smallest) / 6` (as in v114), so a few
/// thousand in cash still gets a tile beside hundreds of thousands.
List<int> _shownWeights(List<int> amounts) {
  final positive = [
    for (final a in amounts)
      if (a > 0) a,
  ];
  if (positive.isEmpty) return amounts;
  final smallest = positive.reduce(min);
  return [
    for (final a in amounts)
      a <= 0 ? 0 : ((1 + log(a / smallest) / ln2 / 6) * 1000).round(),
  ];
}

/// Labelled tiles, larger amounts larger. Tap a tile to pick it (the others
/// fade); tap the picked tile again to open it ([onOpen]), as v114 does.
class Treemap extends StatelessWidget {
  const Treemap({
    super.key,
    required this.tiles,
    required this.selected,
    required this.onSelect,
    this.onOpen,
    this.height = 160,
  });

  final List<(String, int, Color)> tiles;
  final int? selected;
  final ValueChanged<int?> onSelect;
  final ValueChanged<int>? onOpen;
  final double height;

  @override
  Widget build(BuildContext context) {
    // Its own layer: chart animations and taps do not repaint the page.
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final rects = treemapLayout(
              _shownWeights([for (final t in tiles) t.$2]),
              Offset.zero & constraints.biggest,
            );
            return GestureDetector(
              // Picking by position means nothing to a screen reader, which
              // reads the summary the page gives the chart.
              excludeFromSemantics: true,
              onTapDown: (details) {
                for (final (i, rect) in rects.indexed) {
                  if (rect.contains(details.localPosition)) {
                    final open = onOpen;
                    if (i == selected && open != null) {
                      open(i);
                    } else {
                      onSelect(i == selected ? null : i);
                    }
                    return;
                  }
                }
              },
              child: CustomPaint(
                size: Size.infinite,
                painter: _TreemapPainter(
                  tiles: tiles,
                  rects: rects,
                  selected: selected,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A treemap block's fill, the same on both themes: a deep tint of
/// [color], as an account's card, where ink reads at over 7:1 (review 55
/// #2); a block not picked while another is fades further toward the
/// panel.
Color treemapFill(Color color, {bool faded = false}) =>
    faded ? tintOf(color, 0.16) : tintOf(color, 0.4);

/// The words on a treemap block: ink, or muted on a faded one. Both read
/// at 4.5:1 on every [treemapFill] of a category colour.
Color treemapWords({bool faded = false}) =>
    faded ? AppColors.muted : AppColors.ink;

class _TreemapPainter extends CustomPainter {
  _TreemapPainter({
    required this.tiles,
    required this.rects,
    required this.selected,
  });

  final List<(String, int, Color)> tiles;
  final List<Rect> rects;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, (name, _, color)) in tiles.indexed) {
      final rect = rects[i].deflate(2);
      if (rect.isEmpty) continue;
      final picked = i == selected;
      final faded = selected != null && !picked;
      final fill = treemapFill(color, faded: faded);
      final shape = RRect.fromRectAndRadius(
        rect,
        const Radius.circular(Radii.extraSmall),
      );
      canvas.drawRRect(shape, Paint()..color = fill);
      // The solid colour as a thin rule along the top, so the block still
      // says its category at a glance.
      canvas.save();
      canvas.clipRRect(shape);
      canvas.drawRect(
        Rect.fromLTWH(rect.left, rect.top, rect.width, 3),
        Paint()..color = faded ? color.withValues(alpha: 0.4) : color,
      );
      canvas.restore();
      if (rect.width < 36 || rect.height < 20) continue;
      final label = TextStyle(
        fontSize: TextSize.small,
        fontWeight: FontWeight.w600,
        color: treemapWords(faded: faded),
      );
      // On a short block the label sits below the 3 dp rule, not on it
      // (review 65 #5); on a tall one, centred.
      final at = rect.height < 24
          ? rect.center + const Offset(0, 1.5)
          : rect.center;
      paintText(canvas, name, label, at, maxWidth: rect.width - 8);
    }
  }

  @override
  bool shouldRepaint(_TreemapPainter old) =>
      old.selected != selected || old.rects != rects || old.tiles != tiles;
}
