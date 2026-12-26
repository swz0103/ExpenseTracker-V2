// Exception to the radius scale: the home-screen widget matches the
// corners Android draws its widgets with, not the app's own scale.

import 'package:flutter/material.dart';
import 'package:design/components.dart';

import 'package:design/widget_colors.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/display/date.dart';
import 'package:design/words/words.dart';

import '../../../core/formatting/json_fields.dart';
import '../../../core/messages/widget_messages.dart';
import 'widget_parts.dart';

/// What the widget shows with no figure to show: the one face of it.
const _empty = hiddenWidgetFace;

/// 本月概況 at full size: the month, with 支出 and 收入 beside it, over its
/// budget bar, and this week day by day. Without callbacks it is a picture.
class WidgetFace extends StatelessWidget {
  const WidgetFace({
    super.key,
    required this.snapshot,
    this.onOpen,
    this.onExpense,
    this.onIncome,
  });

  final Map<String, Object?>? snapshot;
  final VoidCallback? onOpen;
  final VoidCallback? onExpense;
  final VoidCallback? onIncome;

  @override
  Widget build(BuildContext context) {
    final shown = JsonFields(snapshot ?? _empty);
    final week = shown.wholes('week');
    return WidgetCard(
      radius: 26,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s2,
        Space.s2,
        Space.s3,
      ),
      child: GestureDetector(
        onTap: onOpen,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WidgetHead(
              label: shown.text('title') ?? '',
              figure: shown.text('figure') ?? '',
              onExpense: onExpense,
              onIncome: onIncome,
            ),
            Padding(
              padding: const EdgeInsets.only(right: Space.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WidgetBar(snapshot: shown, height: 8, top: 4),
                  const SizedBox(height: Space.s1),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          shown.text('budget') ?? '',
                          style: widgetNote,
                        ),
                      ),
                      WholeText(
                        shown.text('detail') ?? '',
                        style: widgetNote.copyWith(
                          color: widgetStateColor(shown.text('state')),
                        ),
                      ),
                    ],
                  ),
                  if (week != null && week.length == 7) ...[
                    const SizedBox(height: Space.s2),
                    _Week(
                      week: week,
                      total: shown.text('weekTotal') ?? '',
                      today: shown.whole('today') ?? -1,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 本月概況 one row high: what is left of the budget over its bar, and
/// round − and ＋.
class WidgetRow extends StatelessWidget {
  const WidgetRow({
    super.key,
    required this.snapshot,
    this.onOpen,
    this.onExpense,
    this.onIncome,
  });

  final Map<String, Object?>? snapshot;
  final VoidCallback? onOpen;
  final VoidCallback? onExpense;
  final VoidCallback? onIncome;

  @override
  Widget build(BuildContext context) {
    final shown = JsonFields(snapshot ?? _empty);
    return WidgetCard(
      radius: 31,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s2,
        Space.s2,
        Space.s2,
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: onOpen,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  OneLine(
                    shown.text('shortLabel') ?? shown.text('title') ?? '',
                    style: widgetNote,
                  ),
                  OneLine(
                    shown.text('shortFigure') ?? shown.text('figure') ?? '',
                    style: widgetText(16, WidgetColors.ink),
                  ),
                  WidgetBar(snapshot: shown, height: 6, top: 4),
                ],
              ),
            ),
          ),
          const SizedBox(width: Space.s1),
          WidgetRounds(size: 40, onExpense: onExpense, onIncome: onIncome),
        ],
      ),
    );
  }
}

/// 本週: a bar a day, today's in the accent; days still to come a dot.
class _Week extends StatelessWidget {
  const _Week({required this.week, required this.total, required this.today});

  final List<int> week;
  final String total;
  final int today;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                Words.thisWeek,
                style: widgetText(11, WidgetColors.muted),
              ),
            ),
            if (total.isNotEmpty)
              Text(total, style: widgetText(11, WidgetColors.ink)),
          ],
        ),
        const SizedBox(height: Space.s1),
        SizedBox(
          height: 40,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.s1),
                    child: week[i] < 0
                        ? const Align(
                            alignment: Alignment.bottomCenter,
                            child: SizedBox.square(
                              dimension: 4,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: WidgetColors.dot,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          )
                        : FractionallySizedBox(
                            alignment: Alignment.bottomCenter,
                            heightFactor: week[i] == 0
                                ? 0.0
                                : week[i].clamp(6, 100) / 100,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: i == today
                                    ? WidgetColors.fill
                                    : WidgetColors.bar,
                                borderRadius: BorderRadius.circular(
                                  Radii.small,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.half),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Text(
                  weekdayNames[i],
                  textAlign: TextAlign.center,
                  style: widgetText(
                    10,
                    i == today ? WidgetColors.accent : WidgetColors.muted,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
