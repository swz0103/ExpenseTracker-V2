import 'package:design/design_system.dart';
import 'package:design/dialogs.dart' show chooseOne;
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../../../core/messages/net_worth_messages.dart';
import '../../../core/widgets/calculator.dart';
import '../model/milestones.dart';

/// A milestone's [level] as it is written: 100萬, 5萬. Every one is whole
/// 萬, so a small one is not written in full beside the others.
String milestoneText(int level) {
  final units = level.abs() ~/ Milestones.unit;
  if (units == 0 || units >= 10) return shortAmount(level);
  return NetWorthWords.tenThousands('${level < 0 ? minusSign : ''}$units');
}

/// 里程碑: how far the next one is and about how long that takes, over a
/// ruler of those passed, with their months, the next, and the one after
/// in grey. 改目標 sets how far apart they are.
class MilestoneRuler extends StatelessWidget {
  const MilestoneRuler({
    super.key,
    required this.milestones,
    required this.hidden,
    required this.onStep,
  });

  final Milestones milestones;

  /// Hidden, the marks are dots as well: they say about how much there is.
  final bool hidden;
  final ValueChanged<int> onStep;

  Shown get _shown => Shown(hidden);
  String _level(int level) => _shown.orDots(milestoneText(level));

  Future<void> _change(BuildContext context) async {
    final m = milestones;
    // Nothing stands for a step typed by hand.
    const typed = 0;
    final picked = await chooseOne<int>(
      context,
      [
        ...Milestones.steps,
        if (!Milestones.steps.contains(m.step)) m.step,
        typed,
      ],
      title: NetWorthWords.stepTitle,
      label: (step) => step == typed
          ? NetWorthWords.otherStep
          : step == m.step
          ? NetWorthWords.everyNow(milestoneText(step))
          : NetWorthWords.every(milestoneText(step)),
      detail: (step) {
        if (step == typed) return NetWorthWords.otherStepHint;
        final next = Milestones.nextOver(m.net, step);
        return NetWorthWords.nextWould(
          _level(next),
          _shown.money(next - m.net),
        );
      },
    );
    if (picked == null) return;
    if (picked != typed) return onStep(picked);
    if (!context.mounted) return;
    final step = await showCalculator(
      context,
      title: NetWorthWords.stepTitle,
      initial: m.step,
      color: AppColors.accent,
    );
    if (step != null) onStep(Milestones.stepOf(step));
  }

  @override
  Widget build(BuildContext context) {
    final m = milestones;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          NetWorthWords.milestones,
          trailing: SmallLink(
            NetWorthWords.changeGoal,
            () => _change(context),
            inset: Space.s1,
          ),
        ),
        ColorCard(
          color: AppColors.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KeepFigures(
                      child: Text(
                        NetWorthWords.left(_level(m.next)),
                        semanticsLabel: NetWorthWords.left(
                          _shown.spoken(m.next, sense: AmountSense.plain),
                        ),
                        style: accentLabel,
                      ),
                    ),
                    OneLine(
                      _shown.money(m.gap),
                      semanticsLabel: _shown.spoken(
                        m.gap,
                        sense: AmountSense.plain,
                      ),
                      style: const TextStyle(
                        fontSize: TextSize.figure,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              for (final line in _outlook(m))
                KeepFigures(child: Text(line, style: mutedSmall)),
              const SizedBox(height: Space.s4),
              _Ruler(milestones: m, hidden: hidden),
            ],
          ),
        ),
      ],
    );
  }

  /// About how long the next one takes, in a line or two; why none can be
  /// said, when none can.
  List<String> _outlook(Milestones m) => switch (m) {
    Milestones(:final pace?, :final months?, :final estimate?) => [
      NetWorthWords.inMonths(months, formatYMMM(estimate)),
      NetWorthWords.pace(pace.months, _shown.money(pace.perMonth)),
    ],
    Milestones(outlook: MilestoneOutlook.far, :final pace?) => [
      '${NetWorthWords.far} · '
          '${NetWorthWords.pace(pace.months, _shown.money(pace.perMonth))}',
    ],
    Milestones(:final pace?) => [NetWorthWords.still(pace.months)],
    _ => const [NetWorthWords.young],
  };
}

/// The marks in the order they are passed, joined by a line in colour as
/// far as the net worth has come; one under another where their words do
/// not fit side by side.
class _Ruler extends StatelessWidget {
  const _Ruler({required this.milestones, required this.hidden});

  final Milestones milestones;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final m = milestones;
    final shown = Shown(hidden);
    String said(int level) => shown.spoken(level, sense: AmountSense.plain);
    String written(int level) => shown.orDots(milestoneText(level));
    // How much of the way from the mark under the net worth to the next.
    final way = (m.step - m.gap) / m.step;
    final marks = [
      for (final r in m.reached)
        _Mark(
          level: written(r.level),
          under: switch (r.month) {
            final month? => formatYM(month),
            null => NetWorthWords.beforeBook,
          },
          spoken: switch (r.month) {
            final month? => NetWorthWords.spokenReached(
              said(r.level),
              formatYMMM(month),
            ),
            null => NetWorthWords.spokenBefore(said(r.level)),
          },
          kind: _Kind.reached,
        ),
      _Mark(
        level: written(m.next),
        under: switch (m.estimate) {
          final month? => NetWorthWords.aroundMonth(formatYM(month)),
          null => NetWorthWords.upNext,
        },
        spoken: NetWorthWords.spokenNext(said(m.next), switch (m.estimate) {
          final month? => formatYMMM(month),
          null => null,
        }),
        kind: _Kind.next,
      ),
      _Mark(
        level: written(m.later),
        under: '',
        spoken: NetWorthWords.spokenLater(said(m.later)),
        kind: _Kind.later,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) => _fits(context, marks, box.maxWidth)
          ? _along(marks, way)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final mark in marks) _MarkRow(mark)],
            ),
    );
  }

  /// Whether every mark's words fit under it side by side: 約 2026/11 is
  /// wider than its part of a small phone once the text is larger.
  static bool _fits(BuildContext context, List<_Mark> marks, double width) {
    final each = width / marks.length - Space.half * 2;
    return !largeText(context) &&
        marks.every(
          (mark) =>
              wordsWidth(context, mark.level, mark.levelStyle) *
                      FigureScale.card <=
                  each &&
              wordsWidth(context, mark.under, mutedCaption) *
                      FigureScale.card <=
                  each,
        );
  }

  /// The marks side by side. The line is behind them, from the middle of
  /// the first to the middle of the last, in one piece: a piece a mark
  /// would leave seams between them.
  Widget _along(List<_Mark> marks, double way) {
    final next = milestones.reached.length;
    final last = marks.length - 1;
    return Stack(
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.topCenter,
            child: FractionallySizedBox(
              widthFactor: last / marks.length,
              child: _Way(done: next == 0 ? 0 : (next - 1 + way) / last),
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final mark in marks) Expanded(child: _MarkColumn(mark)),
          ],
        ),
      ],
    );
  }
}

enum _Kind { reached, next, later }

/// A mark of the ruler: its level, what stands under it and how it is
/// read out.
final class _Mark {
  const _Mark({
    required this.level,
    required this.under,
    required this.spoken,
    required this.kind,
  });

  final String level;
  final String under;
  final String spoken;
  final _Kind kind;

  TextStyle get levelStyle => TextStyle(
    fontSize: TextSize.small,
    fontWeight: kind == _Kind.next ? FontWeight.w800 : FontWeight.w600,
    color: switch (kind) {
      _Kind.reached => AppColors.ink,
      _Kind.next => deepOf(AppColors.accent),
      _Kind.later => AppColors.muted,
    },
  );
}

/// A mark's place on the line: a tick for one passed, a flag for the
/// next, an empty one after.
class _Dot extends StatelessWidget {
  const _Dot(this.kind);

  final _Kind kind;

  static const size = 26.0;

  @override
  Widget build(BuildContext context) {
    final filled = solidFill(AppColors.accent);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: kind == _Kind.reached ? filled : AppColors.paper,
        border: Border.all(
          width: 2,
          color: kind == _Kind.later ? AppColors.line : filled,
        ),
      ),
      child: switch (kind) {
        _Kind.reached => GlyphIcon(
          Glyph.check,
          size: 14,
          color: solidMark(AppColors.accent),
        ),
        _Kind.next => GlyphIcon(
          Glyph.flag,
          size: 14,
          color: deepOf(AppColors.accent),
        ),
        _Kind.later => null,
      },
    );
  }
}

class _MarkColumn extends StatelessWidget {
  const _MarkColumn(this.mark);

  final _Mark mark;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: mark.spoken,
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.half),
      child: Column(
        children: [
          _Dot(mark.kind),
          const SizedBox(height: Space.s1),
          OneLine(
            mark.level,
            alignment: Alignment.center,
            style: mark.levelStyle,
          ),
          if (mark.under.isNotEmpty)
            OneLine(
              mark.under,
              alignment: Alignment.center,
              style: mutedCaption,
            ),
        ],
      ),
    ),
  );
}

/// A mark in a row of its own: its level and what else is said of it.
class _MarkRow extends StatelessWidget {
  const _MarkRow(this.mark);

  final _Mark mark;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: mark.spoken,
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s1),
      child: Row(
        children: [
          _Dot(mark.kind),
          const SizedBox(width: Space.s2),
          Expanded(
            child: KeepFigures(
              // The month at the end of the row, or under the level when
              // the row is too short for both.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.s2,
                children: [
                  Text(mark.level, style: mark.levelStyle),
                  if (mark.under.isNotEmpty)
                    Text(mark.under, style: mutedSmall),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The line under the marks, in colour as far as the net worth has come:
/// [done] of it.
class _Way extends StatelessWidget {
  const _Way({required this.done});

  final double done;

  static const _height = 4.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: (_Dot.size - _height) / 2),
    child: SizedBox(
      height: _height,
      child: ColoredBox(
        color: AppColors.line,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: done,
          child: ColoredBox(color: solidFill(AppColors.accent)),
        ),
      ),
    ),
  );
}
