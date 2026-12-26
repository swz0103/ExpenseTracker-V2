// Exception to the radius scale: the home-screen widget matches the
// corners Android draws its widgets with, not the app's own scale.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:design/components.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart' show AppColors;
import 'package:design/widget_colors.dart';
import 'package:design/words/words.dart';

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

/// 支出 and 收入 on a widget: a round − and ＋, [size] across, each pressed
/// in the room of a finger.
class WidgetRounds extends StatelessWidget {
  const WidgetRounds({
    super.key,
    required this.size,
    this.onExpense,
    this.onIncome,
  });

  final double size;
  final VoidCallback? onExpense;
  final VoidCallback? onIncome;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Round(size, '−', Words.expense, WidgetColors.expenseButton, onExpense),
      _Round(size, '＋', Words.income, WidgetColors.incomeButton, onIncome),
    ],
  );
}

class _Round extends StatelessWidget {
  const _Round(this.size, this.mark, this.kind, this.color, this.onTap);

  final double size;
  final String mark;
  final String kind;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: WidgetWords.recordOf(kind),
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox.square(
        dimension: Space.target,
        child: Center(
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Text(
              mark,
              style: widgetText(size / 2, WidgetColors.onButton),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A figure under what it is called, in the colour of its [state], with
/// 支出 and 收入 at the right: the head of a widget.
class WidgetHead extends StatelessWidget {
  const WidgetHead({
    super.key,
    required this.label,
    required this.figure,
    this.detail = '',
    this.state,
    this.onExpense,
    this.onIncome,
  });

  final String label;
  final String figure;

  /// A line under the figure, when there is something to say of it.
  final String detail;
  final String? state;
  final VoidCallback? onExpense;
  final VoidCallback? onIncome;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: WidgetLines(label, figure, detail, size: 24, state: state),
      ),
      WidgetRounds(size: 32, onExpense: onExpense, onIncome: onIncome),
    ],
  );
}

/// The colour of the budget's words for a [state] (status.dart).
Color widgetStateColor(String? state) => switch (state) {
  'over' => WidgetColors.expense,
  'near' => WidgetColors.near,
  _ => WidgetColors.muted,
};

/// A label in the colour of its [state], its figure and a line under it.
class WidgetLines extends StatelessWidget {
  const WidgetLines(
    this.label,
    this.figure,
    this.detail, {
    super.key,
    required this.size,
    this.state,
  });

  final String label;
  final String figure;
  final String detail;

  /// How large [figure] is.
  final double size;
  final String? state;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OneLine(label, style: widgetText(11, widgetStateColor(state))),
      const SizedBox(height: Space.half),
      OneLine(figure, style: widgetText(size, WidgetColors.ink)),
      if (detail.isNotEmpty) ...[
        const SizedBox(height: Space.half),
        Text(detail, style: widgetText(11, WidgetColors.muted)),
      ],
    ],
  );
}
