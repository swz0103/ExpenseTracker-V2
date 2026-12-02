import 'dart:math';

import 'package:flutter/material.dart';

import 'package:design/paint.dart';
import 'package:design/theme.dart';
import 'package:design/shape.dart';
import 'package:design/motion.dart';

/// One stretch of a report: a week, a month, and what came in and went
/// out in it. A stretch still ahead has [ahead] set and no figures.
final class PeriodBucket {
  const PeriodBucket(
    this.label,
    this.income,
    this.expense, {
    this.ahead = false,
  });

  final String label;
  final int income;
  final int expense;
  final bool ahead;
}

/// Income and spending of each stretch as paired columns, with net worth
/// at each stretch's end as a line on its own scale; stretches still
/// ahead stay empty. Tap a stretch to choose it, or drag across to read
/// one after another.
class PeriodBars extends StatelessWidget {
  const PeriodBars({
    super.key,
    required this.buckets,
    required this.selected,
    required this.onSelect,
    this.worth = const [],
    this.height = 170,
  });

  final List<PeriodBucket> buckets;

  /// Net worth at the end of each stretch; null for those ahead.
  final List<int?> worth;
  final int? selected;
  final ValueChanged<int?> onSelect;
  final double height;

  /// Chooses the stretch under [x], one begun, while dragging.
  void _follow(double x, double width) {
    // None to choose: nothing to clamp to (review 92, R92-8).
    if (buckets.isEmpty) return;
    final i = (x / width * buckets.length).floor().clamp(0, buckets.length - 1);
    if (buckets[i].ahead || i == selected) return;
    onSelect(i);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              // Picking by position means nothing to a screen reader, which
              // reads the summary the page gives the chart.
              excludeFromSemantics: true,
              onTapDown: (d) {
                final i = (d.localPosition.dx / width * buckets.length).floor();
                if (i < 0 || i >= buckets.length || buckets[i].ahead) return;
                onSelect(i == selected ? null : i);
              },
              // Dragging across reads each stretch under the finger.
              onHorizontalDragStart: (d) => _follow(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => _follow(d.localPosition.dx, width),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: Motion.of(context, Motion.long4),
                curve: Curves.easeOutCubic,
                builder: (context, grow, _) => CustomPaint(
                  size: Size(width, height),
                  painter: _BarsPainter(buckets, worth, selected, grow),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.buckets, this.worth, this.selected, this.grow);

  final List<PeriodBucket> buckets;
  final List<int?> worth;
  final int? selected;
  final double grow;

  static const _labels = 18.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    final plot = size.height - _labels;
    final slot = size.width / buckets.length;
    final largest = buckets.fold(1, (m, b) => max(m, max(b.income, b.expense)));
    final bar = min(14.0, slot * 0.32);
    final faded = selected != null;
    for (final (i, b) in buckets.indexed) {
      final x = slot * i + slot / 2;
      if (i == selected) {
        canvas.drawRRect(
          RRect.fromLTRBR(
            slot * i + 2,
            0,
            slot * (i + 1) - 2,
            plot,
            const Radius.circular(Radii.small),
          ),
          Paint()..color = AppColors.selected,
        );
      }
      if (!b.ahead) {
        final dim = faded && i != selected;
        for (final (k, (value, color)) in [
          (b.income, markOf(AppColors.positive)),
          (b.expense, markOf(AppColors.negative)),
        ].indexed) {
          final h = barHeight(value, largest, plot) * grow;
          final left = k == 0 ? x - bar - 1 : x + 1;
          canvas.drawRRect(
            RRect.fromLTRBAndCorners(
              left,
              plot - h,
              left + bar,
              plot,
              topLeft: const Radius.circular(Radii.extraSmall),
              topRight: const Radius.circular(Radii.extraSmall),
            ),
            Paint()..color = dim ? color.withValues(alpha: 0.35) : color,
          );
        }
      }
      paintText(
        canvas,
        b.label,
        TextStyle(
          fontSize: TextSize.tiny,
          color: i == selected ? AppColors.ink : AppColors.muted,
          fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
        ),
        Offset(x, size.height - _labels / 2),
      );
    }
    canvas.drawLine(
      Offset(0, plot),
      Offset(size.width, plot),
      Paint()..color = AppColors.line,
    );
    _worthLine(canvas, plot, slot);
  }

  /// Net worth as a line through the stretch centres, filling the upper
  /// part of the plot between its lowest and highest values.
  void _worthLine(Canvas canvas, double plot, double slot) {
    final known = [for (final v in worth) ?v];
    if (known.length < 2) return;
    final low = known.reduce(min);
    final span = max(1, known.reduce(max) - low);
    final points = [
      for (final (i, v) in worth.indexed)
        if (v != null)
          Offset(slot * (i + 0.5), 8 + plot * 0.55 * (1 - (v - low) / span)),
    ];
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..color = markOf(AppColors.investment).withValues(alpha: grow);
    canvas.drawPath(Path()..addPolygon(points, false), paint);
    for (final p in points) {
      canvas.drawCircle(p, 3, Paint()..color = AppColors.white);
      canvas.drawCircle(
        p,
        3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = markOf(AppColors.investment).withValues(alpha: grow),
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.buckets != buckets ||
      old.worth != worth ||
      old.selected != selected ||
      old.grow != grow;
}

/// The height of a bar of [value] in a plot of [plot] whose tallest bar
/// is [largest]: none below nothing, so a stretch whose refunds of earlier
/// purchases outweigh its spending (D65) draws no bar below the baseline
/// (review 92, R92-8).
double barHeight(int value, int largest, double plot) =>
    largest <= 0 ? 0 : plot * max(0, value) / largest;
