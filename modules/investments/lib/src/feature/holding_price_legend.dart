import 'package:design/charts/price_chart.dart' show paintBuyRing;
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

/// Under the chart: how many times was bought, with a buy's ring; and that
/// the line ends on the last close when the price is another. For the eye
/// alone.
class HoldingPriceLegend extends StatelessWidget {
  const HoldingPriceLegend({super.key, required this.buys, required this.last});

  /// How many buys are on the chart: none while amounts are hidden.
  final int buys;

  /// Whether the last point is only the last close, the holding's price
  /// being another, typed by hand.
  final bool last;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Wrap(
      spacing: Space.s4,
      runSpacing: Space.s1,
      alignment: WrapAlignment.center,
      children: [
        if (buys > 0)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: const Size.square(12),
                painter: const _RingPainter(),
              ),
              const SizedBox(width: Space.s1),
              Flexible(
                child: Text(ChartWords.boughtTimes(buys), style: mutedSmall),
              ),
            ],
          ),
        if (last) const Text(ChartWords.endsAtLastClose, style: mutedSmall),
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter();

  @override
  void paint(Canvas canvas, Size size) =>
      paintBuyRing(canvas, size.center(Offset.zero));

  @override
  bool shouldRepaint(_RingPainter old) => false;
}
