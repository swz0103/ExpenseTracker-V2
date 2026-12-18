import 'dart:math';

import 'package:core/foundation_values.dart' show Currency;
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/paint.dart';
import 'package:design/theme.dart';
import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/motion.dart';

/// An account's balance over recent weeks: each bar rises or falls by the
/// week's net change from where the last one ended, finishing on today's
/// balance. The chosen week's change sits above its bar.
class Waterfall extends StatelessWidget {
  const Waterfall({
    super.key,
    required this.weeks,
    required this.balance,
    required this.selected,
    required this.onSelect,
    this.currency = Currency.ntd,
    this.hidden = false,
  });

  /// The Sunday each week starts on and its net change, oldest first.
  final List<(DateTime, int)> weeks;

  /// The balance after the last week.
  final int balance;
  final int selected;
  final ValueChanged<int> onSelect;

  /// The account's currency, which the changes are counted in.
  final String currency;

  /// Whether amounts are hidden: the chosen week's change shows as dots.
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 120,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            // Picking by position means nothing to a screen reader, which
            // reads the summary the page gives the chart.
            excludeFromSemantics: true,
            onTapDown: (d) {
              final index = (d.localPosition.dx / width * weeks.length).floor();
              if (index >= 0 && index < weeks.length) onSelect(index);
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: Motion.of(context, Motion.long2),
              curve: Curves.easeOutCubic,
              builder: (context, grow, _) => CustomPaint(
                size: Size.infinite,
                painter: _WaterfallPainter(
                  weeks: weeks,
                  balance: balance,
                  selected: selected,
                  grow: grow,
                  currency: currency,
                  hidden: hidden,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WaterfallPainter extends CustomPainter {
  _WaterfallPainter({
    required this.weeks,
    required this.balance,
    required this.selected,
    required this.grow,
    required this.currency,
    required this.hidden,
  });

  final List<(DateTime, int)> weeks;
  final int balance;
  final int selected;
  final double grow;
  final String currency;
  final bool hidden;

  @override
  void paint(Canvas canvas, Size size) {
    if (weeks.isEmpty) return;
    const top = 22.0;
    final bottom = size.height - 22;
    final levels = _levels();
    final low = min(0, levels.reduce(min));
    final high = max(0, levels.reduce(max));
    final span = max(1, high - low);
    double y(num v) => bottom - (bottom - top) * (v - low) / span;

    final slot = size.width / weeks.length;
    final bar = min(36.0, slot * 0.46);
    final connector = Paint()
      ..color = AppColors.faint
      ..strokeWidth = 1;
    for (final (i, (weekStart, change)) in weeks.indexed) {
      final centre = slot * (i + 0.5);
      final from = y(levels[i]);
      final to = from + (y(levels[i + 1]) - from) * grow;
      final picked = i == selected;
      final color = change > 0
          ? AppColors.positive
          : change < 0
          ? AppColors.negative
          : AppColors.muted;
      final rect = Rect.fromLTRB(
        centre - bar / 2,
        min(from, to),
        centre + bar / 2,
        max(max(from, to), min(from, to) + 2),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(Radii.extraSmall)),
        Paint()
          ..color = picked || selected < 0
              ? markOf(color)
              : markOf(color).withValues(alpha: 0.5),
      );
      if (i < weeks.length - 1) {
        canvas.drawLine(
          Offset(centre + bar / 2, to),
          Offset(centre + slot - bar / 2, to),
          connector,
        );
      }
      final label = formatMd(weekStart);
      paintText(
        canvas,
        label,
        TextStyle(
          fontSize: TextSize.caption,
          color: picked ? AppColors.ink : AppColors.muted,
          fontWeight: picked ? FontWeight.w700 : FontWeight.w400,
        ),
        Offset(centre, size.height - 6),
        anchor: const Offset(0.5, 1),
      );
      if (picked) {
        _paintPicked(canvas, size, centre, slot, rect, change, color);
      }
    }
  }

  /// The balance before the first week and after each.
  List<int> _levels() {
    var level = balance - weeks.fold<int>(0, (sum, w) => sum + w.$2);
    final levels = <int>[level];
    for (final (_, change) in weeks) {
      level += change;
      levels.add(level);
    }
    return levels;
  }

  /// The chosen week's mark under its name at [centre], and its [change]
  /// in [color] over its bar [rect], at most [slot] wide.
  void _paintPicked(
    Canvas canvas,
    Size size,
    double centre,
    double slot,
    Rect rect,
    int change,
    Color color,
  ) {
    canvas.drawLine(
      Offset(centre - 10, size.height - 1),
      Offset(centre + 10, size.height - 1),
      Paint()
        ..color = AppColors.ink
        ..strokeWidth = 2,
    );
    paintText(
      canvas,
      hidden
          ? '••••'
          : currency == Currency.ntd
          ? signed(change)
          : '${change > 0 ? '+' : ''}${amountIn(change, currency)}',
      TextStyle(
        fontSize: TextSize.small,
        fontWeight: FontWeight.w700,
        color: color,
      ),
      Offset(centre, rect.top - 4),
      anchor: const Offset(0.5, 1),
      maxWidth: slot - 4,
    );
  }

  @override
  bool shouldRepaint(_WaterfallPainter old) =>
      old.selected != selected ||
      old.grow != grow ||
      old.weeks != weeks ||
      old.balance != balance ||
      old.currency != currency ||
      old.hidden != hidden;
}
