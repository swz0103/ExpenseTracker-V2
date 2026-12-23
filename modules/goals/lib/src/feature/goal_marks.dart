import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/goal_plan.dart';
import '../model/words.dart';
import 'goals_looks.dart';

/// 里程碑: a goal's way from its start to its target down one line, 25,
/// 50, 75 and 100% of it with the day each was come to or the month the
/// plan has it by, and 現在 between them. The line is in the goal's colour
/// as far as it has come.
class GoalMarks extends StatelessWidget {
  const GoalMarks({super.key, required this.scope, required this.plan});

  final GoalsScope scope;
  final GoalPlan plan;

  @override
  Widget build(BuildContext context) {
    final color = GoalsScope.colorOf(plan.goal);
    final stops = _stops(color);
    final here = stops.indexWhere((stop) => stop.kind == _Kind.now);
    // Everything down to 現在 is behind; the whole of it once it is there.
    final behind = here < 0 ? stops.length - 1 : here;
    final (done, ahead) = (markOf(color), trackOf(color, 0.3));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, stop) in stops.indexed)
          _StopRow(
            stop,
            color: color,
            above: i == 0
                ? null
                : i <= behind
                ? done
                : ahead,
            below: i == stops.length - 1
                ? null
                : i < behind
                ? done
                : ahead,
          ),
      ],
    );
  }

  List<_Stop> _stops(Color color) {
    final now = _Stop(
      kind: _Kind.now,
      label: '${GoalWords.now} ${scope.money(plan.saved)}',
      spoken: '${GoalWords.now} ${scope.spoken(plan.saved)}',
      beside: '',
    );
    final marks = plan.marks;
    return [
      _Stop(
        kind: _Kind.reached,
        label: GoalWords.start,
        beside: formatYM(plan.goal.since),
      ),
      for (final mark in marks)
        if (mark.reached) _mark(mark),
      if (marks.any((mark) => !mark.reached)) now,
      for (final mark in marks)
        if (!mark.reached) _mark(mark),
    ];
  }

  _Stop _mark(GoalMark mark) {
    final month = switch (mark.planned) {
      final planned? => formatYM(planned.asUtcMidnight),
      null => null,
    };
    return _Stop(
      kind: mark.reached ? _Kind.reached : _Kind.ahead,
      label: GoalWords.mark(mark.percent, scope.money(mark.level)),
      spoken: GoalWords.mark(mark.percent, scope.spoken(mark.level)),
      beside: switch ((mark, month)) {
        (GoalMark(:final reachedOn?), _) => formatYMd(reachedOn),
        (GoalMark(reached: true), _) => GoalWords.fromStart,
        (GoalMark(late: true), final month?) => GoalWords.late(month),
        (_, final month?) => month,
        _ => '',
      },
      besideSpoken: switch ((mark, month)) {
        (GoalMark(:final reachedOn?), _) => GoalWords.spokenReachedOn(
          formatYMd(reachedOn),
        ),
        (GoalMark(reached: false, late: false), final month?) =>
          GoalWords.spokenPlanned(month),
        _ => null,
      },
      late: mark.late,
    );
  }
}

enum _Kind { reached, now, ahead }

/// A stop on the way: its words, what is said [beside] them, and whether
/// its month went by without it.
final class _Stop {
  const _Stop({
    required this.kind,
    required this.label,
    required this.beside,
    this.spoken,
    this.besideSpoken,
    this.late = false,
  });

  final _Kind kind;
  final String label;
  final String? spoken;
  final String beside;

  /// What a screen reader says for [beside], where the tick or the empty
  /// dot says it to the eye: that it was come to, or is planned.
  final String? besideSpoken;
  final bool late;
}

class _StopRow extends StatelessWidget {
  const _StopRow(
    this.stop, {
    required this.color,
    required this.above,
    required this.below,
  });

  final _Stop stop;
  final Color color;

  /// The line's colour up to the stop before and down to the next; none
  /// at its ends.
  final Color? above;
  final Color? below;

  @override
  Widget build(BuildContext context) {
    final now = stop.kind == _Kind.now;
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _Dot.size,
              child: CustomPaint(
                painter: _LinePainter(above: above, below: below),
                child: Center(child: _Dot(stop.kind, color)),
              ),
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s2),
                // The month under the words when both do not fit in a row.
                child: KeepFigures(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Space.s2,
                    children: [
                      Text(
                        stop.label,
                        semanticsLabel: stop.spoken,
                        style: TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: now ? FontWeight.w800 : FontWeight.w600,
                          color: now
                              ? deepOf(color)
                              : stop.kind == _Kind.ahead
                              ? AppColors.muted
                              : AppColors.ink,
                        ),
                      ),
                      if (stop.beside.isNotEmpty)
                        Text(
                          stop.beside,
                          semanticsLabel: stop.besideSpoken,
                          style: TextStyle(
                            fontSize: TextSize.small,
                            fontWeight: stop.late
                                ? FontWeight.w800
                                : FontWeight.w400,
                            color: stop.late
                                ? AppColors.negative
                                : AppColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A stop's place on the line: a tick for one passed, a full dot for
/// 現在, an empty one for what is ahead.
class _Dot extends StatelessWidget {
  const _Dot(this.kind, this.color);

  final _Kind kind;
  final Color color;

  static const size = 22.0;

  @override
  Widget build(BuildContext context) {
    final filled = solidFill(color);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: kind == _Kind.reached ? filled : AppColors.paper,
        border: Border.all(
          width: 2,
          color: kind == _Kind.ahead ? AppColors.line : filled,
        ),
      ),
      child: switch (kind) {
        _Kind.reached => GlyphIcon(
          Glyph.check,
          size: 12,
          color: solidMark(color),
        ),
        _Kind.now => Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(shape: BoxShape.circle, color: filled),
        ),
        _Kind.ahead => null,
      },
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({required this.above, required this.below});

  final Color? above;
  final Color? below;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final mid = size.height / 2;
    void line(Color? color, double from, double to) {
      if (color == null) return;
      canvas.drawLine(
        Offset(x, from),
        Offset(x, to),
        Paint()
          ..color = color
          ..strokeWidth = 4,
      );
    }

    line(above, 0, mid);
    line(below, mid, size.height);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.above != above || old.below != below;
}
