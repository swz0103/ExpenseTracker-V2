// Exception to the radius scale: the home-screen widget matches the
// corners Android draws its widgets with, not the app's own scale.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:design/theme.dart' show AppColors;
import 'package:design/widget_colors.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';

import '../../../core/formatting/json_fields.dart';
import '../../../core/messages/widget_messages.dart';

/// The widget's small grey words: the budget line and the week's days.
final widgetNote = widgetText(10.5, WidgetColors.muted);

TextStyle widgetText(double size, Color color) => TextStyle(
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: color,
  height: 1.15,
  decoration: TextDecoration.none,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// A widget's card.
class WidgetCard extends StatelessWidget {
  const WidgetCard({
    super.key,
    required this.radius,
    required this.padding,
    required this.child,
  });

  final double radius;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: WidgetColors.card,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(
            color: AppColors.float,
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      // Merged, not replaced: the app's fonts (Chinese among them) stay.
      child: DefaultTextStyle.merge(
        style: const TextStyle(decoration: TextDecoration.none),
        child: child,
      ),
    );
  }
}

/// The share of the budget used, and a gold mark at how far through the
/// month today is.
class WidgetBar extends StatelessWidget {
  const WidgetBar({
    super.key,
    required this.snapshot,
    required this.height,
    required this.top,
  });

  final JsonFields snapshot;
  final double height;
  final double top;

  @override
  Widget build(BuildContext context) {
    final progress = snapshot.whole('progress');
    if (progress == null) return const SizedBox.shrink();
    final pace = snapshot.whole('pace');
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            final round = BorderRadius.circular(height / 2);
            return Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: WidgetColors.track,
                      borderRadius: round,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: width * progress.clamp(0, 100) / 100,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: WidgetColors.fill,
                      borderRadius: round,
                    ),
                  ),
                ),
                if (pace != null && pace > 0)
                  Positioned(
                    left: math.max(0.0, width * pace.clamp(0, 100) / 100 - 2),
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: const ColoredBox(color: WidgetColors.pace),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 支出 or 收入 at the foot of a widget.
class WidgetHalf extends StatelessWidget {
  const WidgetHalf({
    super.key,
    required this.label,
    required this.mark,
    required this.color,
    required this.tint,
    this.onTap,
  });

  final String label;
  final String mark;
  final Color color;
  final Color tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: WidgetWords.recordOf(label),
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(Radii.large),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(mark, style: widgetText(15, color)),
              const SizedBox(width: Space.s2),
              Text(label, style: widgetText(14, color)),
            ],
          ),
        ),
      ),
    );
  }
}
