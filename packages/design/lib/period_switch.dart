import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'package:core/time/month_arithmetic.dart';

import 'components/colours.dart';
import 'components/one_line.dart';
import 'display/date.dart';
import 'glyphs.dart';
import 'haptics.dart';
import 'motion.dart';
import 'period_picker.dart';
import 'shape.dart';
import 'spacing.dart';
import 'theme.dart';
import 'words/words.dart';

/// The month a page shows, on a row of its own under the page's title:
/// 「10 月 2026 ▾」 as [PeriodSwitch] draws it. A tap opens the months to
/// pick one ([pickMonth]), 回本月 stands at the right while another month
/// than [now] is shown.
class MonthSwitch extends StatelessWidget {
  const MonthSwitch({
    super.key,
    required this.month,
    required this.now,
    required this.onChanged,
    this.earliest,
    this.latest,
    this.firstYear,
    this.onPick,
  });

  final (int, int) month;

  /// The month today is in.
  final (int, int) now;
  final ValueChanged<(int, int)> onChanged;

  /// The first and the last month that may be chosen.
  final (int, int)? earliest;
  final (int, int)? latest;

  /// The first year the months to pick from go back to, such as the
  /// book's first; [earliest]'s when not given.
  final int? firstYear;

  /// Opens the page's own list of months, such as 預算管理's year of them,
  /// rather than [pickMonth].
  final VoidCallback? onPick;

  /// What a step of [by] months from [month] does, null past the first or
  /// the last: also for a page that is swiped anywhere ([SidewaysSteps]).
  static VoidCallback? step(
    (int, int) month,
    int by,
    ValueChanged<(int, int)> onChanged, {
    (int, int)? earliest,
    (int, int)? latest,
  }) {
    final next = shiftMonth(month.$1, month.$2, by);
    final at = monthIndex(next.$1, next.$2);
    if (earliest != null && at < monthIndex(earliest.$1, earliest.$2)) {
      return null;
    }
    if (latest != null && at > monthIndex(latest.$1, latest.$2)) return null;
    return () => onChanged(next);
  }

  Future<void> _pick(BuildContext context) async {
    final picked = await pickMonth(
      context,
      chosen: month,
      now: now,
      earliest: earliest,
      latest: latest,
      firstYear: firstYear,
    );
    if (picked != null && picked != month) onChanged(picked);
  }

  VoidCallback? _by(int by) =>
      step(month, by, onChanged, earliest: earliest, latest: latest);

  @override
  Widget build(BuildContext context) {
    final (year, m) = month;
    return PeriodSwitch(
      label: formatMMM(m),
      beside: '$year',
      spoken: formatYMMM(DateTime.utc(year, m)),
      previousLabel: Words.previousMonth,
      nextLabel: Words.nextMonth,
      onPrevious: _by(-1),
      onNext: _by(1),
      onPick: onPick ?? () => _pick(context),
      pickHint: Words.pickMonth,
      back: month == now ? null : (Words.backToMonth, () => onChanged(now)),
    );
  }
}

/// What a page shows in place of a [MonthSwitch] while it is not one
/// month's, such as 全部月份 for a search: as large and as tall, so
/// nothing under it moves, and nothing to press (A56, F12).
class PeriodName extends StatelessWidget {
  const PeriodName(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: Space.target),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: OneLine(
        label,
        style: const TextStyle(
          fontSize: TextSize.figure,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

/// The month, year or draw a page shows, large at the left with its year
/// small beside it and a ▾ (2026-12-25): a tap on it opens the others to
/// pick from, a swipe across goes to the one before or after. There are no
/// arrows, so it is not taken for the page's own 返回; a screen reader has
/// the two steps as actions of the words.
class PeriodSwitch extends StatelessWidget {
  const PeriodSwitch({
    super.key,
    required this.label,
    this.beside,
    this.spoken,
    required this.previousLabel,
    required this.nextLabel,
    this.onPrevious,
    this.onNext,
    required this.onPick,
    required this.pickHint,
    this.back,
  });

  /// 「10 月」, and small beside it 「2026」.
  final String label;
  final String? beside;

  /// Both as a screen reader says them, when not as written.
  final String? spoken;

  /// What the two steps are called, such as 上個月 and 下個月; one with
  /// nothing to go to is null.
  final String previousLabel;
  final String nextLabel;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  /// What a tap on the words opens, and what a screen reader says it does.
  final VoidCallback onPick;
  final String pickHint;

  /// 「回本月」 and what does it, while another is shown.
  final (String, VoidCallback)? back;

  @override
  Widget build(BuildContext context) {
    final back = this.back;
    return SidewaysSteps(
      onPrevious: onPrevious,
      onNext: onNext,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _words(),
            ),
          ),
          if (back != null) _back(back.$1, back.$2),
        ],
      ),
    );
  }

  Widget _words() {
    final previous = onPrevious;
    final next = onNext;
    final beside = this.beside;
    return Semantics(
      button: true,
      label: spoken ?? label,
      hint: pickHint,
      onTap: onPick,
      customSemanticsActions: {
        CustomSemanticsAction(label: previousLabel): ?previous,
        CustomSemanticsAction(label: nextLabel): ?next,
      },
      excludeSemantics: true,
      child: InkWell(
        onTap: onPick,
        borderRadius: BorderRadius.circular(Radii.small),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text.rich(
                    TextSpan(
                      text: label,
                      children: [
                        if (beside != null)
                          TextSpan(
                            text: '  $beside',
                            style: const TextStyle(
                              fontSize: TextSize.body,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                        // On the line itself, so it stays level with the
                        // words it follows, large or small, and grows and
                        // shrinks with them.
                        WidgetSpan(
                          alignment: PlaceholderAlignment.aboveBaseline,
                          baseline: TextBaseline.alphabetic,
                          // Const, so the words are not laid out again
                          // each time the page is built.
                          child: beside == null
                              ? const _DownMark(TextSize.figure)
                              : const _DownMark(TextSize.body),
                        ),
                      ],
                    ),
                    style: const TextStyle(
                      fontSize: TextSize.figure,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _back(String label, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      minimumSize: const Size.square(Space.target),
      padding: const EdgeInsetsDirectional.only(start: Space.s3),
      foregroundColor: deepOf(AppColors.accent),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: TextSize.small,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// The small solid ▾ after the words: that they open something. As large
/// as goes with words of [text], and at the middle of how high their
/// figures stand.
class _DownMark extends StatelessWidget {
  const _DownMark(this.text);

  final double text;

  /// How high a figure stands, as a share of its text size.
  static const _figures = 0.7;

  @override
  Widget build(BuildContext context) {
    // Beside small words no smaller than can be told from a dot.
    final width = max(9.0, text * 0.55);
    final height = width * 0.62;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: width * 0.7,
        bottom: (text * _figures - height) / 2,
      ),
      child: CustomPaint(
        size: Size(width, height),
        painter: const _DownPainter(AppColors.muted),
      ),
    );
  }
}

class _DownPainter extends CustomPainter {
  const _DownPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Its corners rounded: each side ends short of the corner, a curve
    // through the corner joins it to the next.
    final corners = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(size.width / 2, size.height),
    ];
    final shape = Path();
    for (final (i, corner) in corners.indexed) {
      final from = Offset.lerp(corner, corners[(i + 2) % 3], _round)!;
      final to = Offset.lerp(corner, corners[(i + 1) % 3], _round)!;
      if (i == 0) {
        shape.moveTo(from.dx, from.dy);
      } else {
        shape.lineTo(from.dx, from.dy);
      }
      shape.quadraticBezierTo(corner.dx, corner.dy, to.dx, to.dy);
    }
    canvas.drawPath(shape..close(), Paint()..color = color);
  }

  /// How far from a corner its curve starts, as a share of the side.
  static const _round = 0.22;

  @override
  bool shouldRepaint(_DownPainter old) => old.color != color;
}

/// [child] swiped sideways: to the right for what comes before, to the
/// left for what comes after, as the pages of a book are turned; nothing
/// where there is none. What [child] itself drags sideways, such as a
/// chart or a row's own slide, comes first.
class SidewaysSteps extends StatelessWidget {
  const SidewaysSteps({
    super.key,
    required this.onPrevious,
    required this.onNext,
    required this.child,
  });

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    // The steps are said by what they move, not by the whole page.
    excludeFromSemantics: true,
    onHorizontalDragEnd: (details) {
      final speed = details.primaryVelocity ?? 0;
      if (speed.abs() < Motion.flingSpeed) return;
      final step = speed < 0 ? onNext : onPrevious;
      if (step == null) return;
      Haptics.selection();
      step();
    },
    child: child,
  );
}

/// A calendar's [month] over its [days], in a panel: the month in the
/// middle between an arrow to the one before and one to the one after,
/// greyed out at either end; a swipe across the days steps as well.
class MonthPager extends StatelessWidget {
  const MonthPager({
    super.key,
    required this.month,
    this.earliest,
    required this.latest,
    required this.onChanged,
    required this.days,
  });

  final (int, int) month;

  /// The first and the last month that may be chosen.
  final (int, int)? earliest;
  final (int, int) latest;
  final ValueChanged<(int, int)> onChanged;
  final Widget days;

  VoidCallback? _step(int by) => MonthSwitch.step(
    month,
    by,
    onChanged,
    earliest: earliest,
    latest: latest,
  );

  @override
  Widget build(BuildContext context) {
    final (year, m) = month;
    final previous = _step(-1);
    final next = _step(1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _arrow(Glyph.back, Words.previousMonth, previous),
            Expanded(
              child: OneLine(
                formatYMMM(DateTime.utc(year, m)),
                alignment: Alignment.center,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _arrow(Glyph.next, Words.nextMonth, next),
          ],
        ),
        const SizedBox(height: Space.s1),
        SidewaysSteps(onPrevious: previous, onNext: next, child: days),
      ],
    );
  }

  static Widget _arrow(Glyph glyph, String name, VoidCallback? onPressed) =>
      IconButton(
        tooltip: name,
        onPressed: onPressed,
        icon: GlyphIcon(
          glyph,
          size: 18,
          color: onPressed == null ? AppColors.faint : AppColors.muted,
        ),
      );
}
