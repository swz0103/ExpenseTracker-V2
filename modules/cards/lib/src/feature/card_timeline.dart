import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/card_summary.dart';
import '../model/words.dart';

/// Where today stands between a card's last close and its next: 結帳,
/// 今天, 繳款 and 下次結帳 in the order of their days, joined by a line
/// whose part gone by is in the card's colour. A tap on 下次結帳 moves it.
/// With large text the days go one under another.
class CardTimeline extends StatelessWidget {
  const CardTimeline({
    super.key,
    required this.card,
    required this.color,
    required this.onMoveClose,
  });

  final CardSummary card;
  final Color color;
  final VoidCallback onMoveClose;

  @override
  Widget build(BuildContext context) {
    // A bill due today is still ahead, as is a close today.
    final stops = [
      (CardWords.closed, card.end, 0),
      (CardWords.today, card.today, 1),
      (CardWords.dueDate, card.due, 2),
      (CardWords.nextClose, card.nextClose, 3),
    ]..sort((a, b) => a.$2 == b.$2 ? a.$3 - b.$3 : a.$2.compareTo(b.$2));
    final now = stops.indexWhere((s) => s.$3 == 1);
    final marks = [
      for (final (i, (label, day, kind)) in stops.indexed)
        _Stop(
          label: label,
          day: day,
          color: color,
          reached: i <= now,
          isToday: kind == 1,
          spoken: kind == 1
              ? CardWords.todayOf(
                  card.daysGone,
                  countOf(card.cycleDays, CountUnit.days),
                )
              : null,
          onTap: kind == 3 ? onMoveClose : null,
          before: i == 0 ? null : i <= now,
          after: i == stops.length - 1 ? null : i < now,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s2),
      child: largeText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: marks,
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final mark in marks) Expanded(child: mark)],
            ),
    );
  }
}

/// One day of [CardTimeline]: its dot on the line, its name and the day.
class _Stop extends StatelessWidget {
  const _Stop({
    required this.label,
    required this.day,
    required this.color,
    required this.reached,
    required this.isToday,
    required this.spoken,
    required this.onTap,
    required this.before,
    required this.after,
  });

  final String label;
  final DateTime day;
  final Color color;

  /// Whether the day has come.
  final bool reached;
  final bool isToday;

  /// What a screen reader says after the day.
  final String? spoken;
  final VoidCallback? onTap;

  /// Whether the line to the stop before, and to the one after, has gone
  /// by; null at an end.
  final bool? before;
  final bool? after;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: TextSize.small,
      fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
      color: isToday ? deepOf(color) : AppColors.muted,
    );
    final date = formatMd(day);
    final pencil = onTap == null
        ? null
        : const GlyphIcon(Glyph.edit, size: 12, color: AppColors.muted);
    final Widget shown = largeText(context)
        ? Row(
            children: [
              _dot(),
              const SizedBox(width: Space.s2),
              Expanded(child: Text(label, style: style)),
              KeepFigures(child: Text(date, style: style)),
              if (pencil != null) ...[const SizedBox(width: Space.s1), pencil],
            ],
          )
        : Column(
            children: [
              Row(
                children: [
                  Expanded(child: _line(before)),
                  _dot(),
                  Expanded(child: _line(after)),
                ],
              ),
              const SizedBox(height: Space.s1),
              OneLine(label, alignment: Alignment.center, style: style),
              // Shrunk by a hair rather than past its quarter of the line.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(date, style: style),
                    if (pencil != null) ...[
                      const SizedBox(width: Space.half),
                      pencil,
                    ],
                  ],
                ),
              ),
            ],
          );
    final said = Semantics(
      // Each day its own stop, not one long line of all four.
      container: true,
      label: [label, date, ?spoken].join('，'),
      hint: onTap == null ? null : CardWords.moveCloseHint,
      button: onTap != null,
      excludeSemantics: true,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.target),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s1),
          child: shown,
        ),
      ),
    );
    return onTap == null
        ? said
        : InkWell(
            key: Keys.moveClose,
            excludeFromSemantics: true,
            onTap: onTap,
            child: said,
          );
  }

  Widget _line(bool? gone) => Container(
    height: 3,
    color: switch (gone) {
      null => AppColors.none,
      true => markOf(color),
      false => tintOf(color, 0.3),
    },
  );

  Widget _dot() {
    final size = isToday ? 14.0 : 10.0;
    return SizedBox(
      width: 14,
      height: 14,
      child: Center(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: reached ? markOf(color) : tintOf(color, 0.3),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
