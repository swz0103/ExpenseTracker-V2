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
///
/// Each label is laid out once and kept ([_Labels]), not on every frame
/// of the bars growing or of a drag; where the bars are narrower than
/// their labels, as ten years of months are, only every k-th is named, so
/// none runs into another, and the one picked always (review 155 R155-3).
/// Every stretch still reads out when tapped or dragged over.
///
/// With [spoken], a screen reader reaches each stretch not ahead on its
/// own, in order, read as [spoken] words it, and picks it with a double
/// tap.
class PeriodBars extends StatefulWidget {
  const PeriodBars({
    super.key,
    required this.buckets,
    required this.selected,
    required this.onSelect,
    this.worth = const [],
    this.height = 170,
    this.spoken,
  });

  /// What a screen reader says of a stretch: its name and figures.
  final String Function(PeriodBucket bucket)? spoken;

  final List<PeriodBucket> buckets;

  /// Net worth at the end of each stretch; null for those ahead.
  final List<int?> worth;
  final int? selected;
  final ValueChanged<int?> onSelect;
  final double height;

  @override
  State<PeriodBars> createState() => _PeriodBarsState();
}

class _PeriodBarsState extends State<PeriodBars> {
  final _labels = _Labels();

  List<PeriodBucket> get buckets => widget.buckets;
  int? get selected => widget.selected;
  ValueChanged<int?> get onSelect => widget.onSelect;

  @override
  void didUpdateWidget(PeriodBars old) {
    super.didUpdateWidget(old);
    // Other stretches, other words: those of the last are let go of.
    final was = old.buckets;
    if (was.length != buckets.length ||
        was.indexed.any((b) => b.$2.label != buckets[b.$1].label)) {
      _labels.clear();
    }
  }

  @override
  void dispose() {
    _labels.dispose();
    super.dispose();
  }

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
    final height = widget.height;
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final bars = GestureDetector(
              // Picking by position means nothing to a screen reader, which
              // reads each stretch's own node ([PeriodBars.spoken]) and the
              // summary the page gives the chart.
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
                  painter: _BarsPainter(
                    buckets,
                    widget.worth,
                    selected,
                    grow,
                    _labels,
                  ),
                ),
              ),
            );
            final spoken = widget.spoken;
            if (spoken == null) return bars;
            // A node for each stretch over its own bars, holding no touch
            // of its own: the finger still reaches the bars beneath.
            return Stack(
              children: [
                bars,
                Positioned.fill(
                  child: Row(
                    children: [
                      for (final (i, b) in buckets.indexed)
                        Expanded(
                          child: b.ahead
                              ? const SizedBox.shrink()
                              : Semantics(
                                  container: true,
                                  selected: i == selected,
                                  button: true,
                                  label: spoken(b),
                                  onTap: () =>
                                      onSelect(i == selected ? null : i),
                                  child: const SizedBox.expand(),
                                ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The labels under the bars, each laid out once in each of its looks,
/// picked or not, and kept while the chart shows the same stretches: let
/// go of when the theme turns (a [Shade]'s colour is set when laid out)
/// or the phone's fonts change, which it tells its painter of.
final class _Labels extends ChangeNotifier {
  _Labels() {
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  final _kept = <(String, bool), TextPainter>{};
  var _dark = Shade.dark;

  /// [label] laid out as the chart draws it, [picked] or not.
  TextPainter of(String label, {required bool picked}) {
    if (_dark != Shade.dark) {
      clear();
      _dark = Shade.dark;
    }
    return _kept[(label, picked)] ??= layoutText(
      label,
      TextStyle(
        fontSize: TextSize.tiny,
        color: picked ? AppColors.ink : AppColors.muted,
        fontWeight: picked ? FontWeight.w700 : FontWeight.w400,
      ),
    );
  }

  void clear() {
    for (final painter in _kept.values) {
      painter.dispose();
    }
    _kept.clear();
  }

  void _fontsChanged() {
    clear();
    notifyListeners();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    clear();
    super.dispose();
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.buckets, this.worth, this.selected, this.grow, this.labels)
    : super(repaint: labels);

  final List<PeriodBucket> buckets;
  final List<int?> worth;
  final int? selected;
  final double grow;
  final _Labels labels;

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
    }
    _paintLabels(canvas, size, slot);
    canvas.drawLine(
      Offset(0, plot),
      Offset(size.width, plot),
      Paint()..color = AppColors.line,
    );
    _worthLine(canvas, plot, slot);
  }

  /// The stretches' labels under the bars, centred on each: all where
  /// they fit, else every k-th, with the one picked always and those it
  /// would run into left out.
  void _paintLabels(Canvas canvas, Size size, double slot) {
    TextPainter label(int i) =>
        labels.of(buckets[i].label, picked: i == selected);
    final widest = [
      for (final b in buckets) labels.of(b.label, picked: false).width,
    ].reduce(max);
    final every = widest <= slot ? 1 : (widest / slot).ceil();
    final picked = selected;
    final pickedWidth = picked == null || picked >= buckets.length
        ? null
        : label(picked).width;
    for (var i = 0; i < buckets.length; i++) {
      final text = label(i);
      if (every > 1 && i != picked) {
        if (i % every != 0) continue;
        // Kept clear of the one picked.
        if (pickedWidth != null &&
            (i - picked!).abs() * slot < (text.width + pickedWidth) / 2) {
          continue;
        }
      }
      text.paint(
        canvas,
        Offset(slot * i + slot / 2, size.height - _labels / 2) -
            Offset(text.width / 2, text.height / 2),
      );
    }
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
      old.grow != grow ||
      old.labels != labels;
}

/// The height of a bar of [value] in a plot of [plot] whose tallest bar
/// is [largest]: none below nothing, so a stretch whose refunds of earlier
/// purchases outweigh its spending (D65) draws no bar below the baseline
/// (review 92, R92-8).
double barHeight(int value, int largest, double plot) =>
    largest <= 0 ? 0 : plot * max(0, value) / largest;
