import 'dart:math' as math;

import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/recap.dart';
import '../model/words.dart';
import 'recap_looks.dart';
import 'story_card.dart';

/// 最常去: the merchant gone to most as a card of stamps, one a visit with
/// its day, what it came to and when it is mostly gone to; then the next
/// two.
class VisitsCard extends StatelessWidget {
  const VisitsCard({
    super.key,
    required this.scope,
    required this.month,
    required this.story,
  });

  final RecapScope scope;
  final YearMonth month;
  final VisitsStory story;

  static const _color = Palette.rose;

  @override
  Widget build(BuildContext context) => StoryCard(
    month: month,
    title: RecapWords.often,
    children: [
      Text(story.merchant, style: _name),
      StoryFigure(RecapWords.times(story.days.length)),
      const SizedBox(height: Space.s3),
      _Stamps(days: story.days, color: _color),
      const SizedBox(height: Space.s4),
      FigureColumns([
        FigureColumn(
          label: RecapWords.spentThere,
          value: scope.money(story.spent),
          spoken: scope.spoken(story.spent),
        ),
        FigureColumn(
          label: RecapWords.eachVisit,
          value: scope.money(story.each),
          spoken: scope.spoken(story.each),
        ),
        if (story.habit case final habit?)
          FigureColumn(
            label: RecapWords.habit,
            value: switch (habit) {
              VisitHabit.weekends => RecapWords.weekends,
              VisitHabit.weekdays => RecapWords.weekdays,
              VisitHabit.both => RecapWords.anyDay,
            },
          ),
      ]),
      if (story.next.isNotEmpty) ...[
        const SizedBox(height: Space.s4),
        const Text(RecapWords.next, style: mutedSmall),
        const SizedBox(height: Space.s2),
        SmallCards([
          for (final (merchant, times, spent) in story.next)
            SmallCard(
              color: _color,
              title: merchant,
              detail: _next(times, scope.money(spent)),
              spoken: _next(times, scope.spoken(spent)),
            ),
        ]),
      ],
    ],
  );

  static String _next(int times, String spent) =>
      RecapWords.together([RecapWords.times(times), spent]);

  static const _name = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w700,
  );
}

/// Five stamps a row, two rows or more, the places not yet stamped drawn
/// as dashed rings; past twenty, how many more there were.
class _Stamps extends StatelessWidget {
  const _Stamps({required this.days, required this.color});

  final List<DateTime> days;
  final Color color;

  static const _perRow = 5;
  static const _most = 20;

  @override
  Widget build(BuildContext context) {
    final shown = math.min(days.length, _most);
    final places = math.max(
      (shown + _perRow - 1) ~/ _perRow * _perRow,
      _perRow * 2,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var row = 0; row < places; row += _perRow)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s1),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = row; i < row + _perRow; i++)
                  i < shown
                      ? _Stamp(
                          day: days[i],
                          turn: _turns[i % _turns.length],
                          color: color,
                        )
                      : _Place(color: color),
              ],
            ),
          ),
        if (days.length > shown)
          Text(
            RecapWords.moreStamps(days.length - shown),
            textAlign: TextAlign.end,
            style: mutedSmall,
          ),
      ],
    );
  }

  /// How far each is turned, as stamps put down by hand are.
  static const _turns = [-0.12, 0.08, -0.04, 0.14, -0.09, 0.05, -0.15];
}

/// Five side by side fit a card on the narrowest phone (320 dp).
const _stampSize = 46.0;

class _Stamp extends StatelessWidget {
  const _Stamp({required this.day, required this.turn, required this.color});

  final DateTime day;
  final double turn;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final mark = badgeOf(color);
    return Transform.rotate(
      angle: turn,
      child: Container(
        width: _stampSize,
        height: _stampSize,
        padding: const EdgeInsets.all(Space.s1),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: mark.ground,
          border: Border.all(color: markOf(color), width: 2),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatMd(day),
            style: TextStyle(
              fontSize: TextSize.caption,
              fontWeight: FontWeight.w800,
              color: mark.words,
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the next stamp would go.
class _Place extends StatelessWidget {
  const _Place({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size.square(_stampSize),
      painter: _DashedRing(pastMarkOf(color)),
    ),
  );
}

class _DashedRing extends CustomPainter {
  const _DashedRing(this.color);

  final Color color;

  static const _dashes = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const step = 2 * math.pi / _dashes;
    for (var i = 0; i < _dashes; i++) {
      canvas.drawArc(
        (Offset.zero & size).deflate(1),
        i * step,
        step * 0.6,
        false,
        ring,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedRing old) => old.color != color;
}
