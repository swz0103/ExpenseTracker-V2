import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/widget_colors.dart';
import 'package:flutter/material.dart';

import '../../../core/messages/widget_messages.dart';

/// A home-screen widget drawn small, as a picture beside its name: where
/// its figure, its bar, its two buttons and its entries stand.
class WidgetSketch extends StatelessWidget {
  const WidgetSketch(this.kind, {super.key});

  final HomeWidgetKind kind;

  static Widget _bar(double width, Color color, [double height = 4]) =>
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(Radii.extraSmall),
        ),
      );

  static Widget _dot(Color color) => Container(
    width: 11,
    height: 11,
    margin: const EdgeInsets.only(left: 3),
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  /// The figure at the left, 支出 and 收入 at the right.
  static Widget _head(Widget figure) => Row(
    children: [
      figure,
      const Spacer(),
      _dot(WidgetColors.expenseButton),
      _dot(WidgetColors.incomeButton),
    ],
  );

  /// [count] entries of 一鍵記, side by side.
  static Widget _tiles(int count, double height) => Row(
    children: [
      for (var i = 0; i < count; i++) ...[
        if (i > 0) const SizedBox(width: Space.s1),
        Expanded(child: _bar(0, WidgetColors.bar, height)),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: Space.s1);
    final (height, parts) = switch (kind) {
      HomeWidgetKind.summary => (
        46.0,
        [
          _head(_bar(28, WidgetColors.ink, 6)),
          gap,
          _bar(66, WidgetColors.fill),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final day in const [6.0, 10.0, 4.0, 11.0, 7.0]) ...[
                Container(width: 9, height: day, color: WidgetColors.bar),
                const SizedBox(width: Space.s1),
              ],
            ],
          ),
        ],
      ),
      HomeWidgetKind.budget => (
        28.0,
        [
          _head(
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(20, WidgetColors.ink, 5),
                const SizedBox(height: Space.s1),
                _bar(34, WidgetColors.fill),
              ],
            ),
          ),
        ],
      ),
      HomeWidgetKind.today => (
        46.0,
        [
          _bar(24, WidgetColors.dot),
          gap,
          _bar(38, WidgetColors.ink, 7),
          gap,
          _bar(46, WidgetColors.fill),
        ],
      ),
      HomeWidgetKind.usual => (
        34.0,
        [_bar(20, WidgetColors.dot), gap, _tiles(4, 13)],
      ),
      HomeWidgetKind.combined => (
        46.0,
        [
          _head(_bar(28, WidgetColors.ink, 6)),
          gap,
          _bar(66, WidgetColors.fill),
          gap,
          _tiles(3, 9),
        ],
      ),
    };
    return Container(
      width: kind == HomeWidgetKind.today ? 62 : 90,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: Space.s2),
      decoration: BoxDecoration(
        color: WidgetColors.card,
        borderRadius: BorderRadius.circular(
          kind == HomeWidgetKind.budget ? Radii.full : Radii.medium,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: parts,
      ),
    );
  }
}
