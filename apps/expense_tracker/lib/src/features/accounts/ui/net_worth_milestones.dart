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
      NetWorthWords.pace(pace.months, _shown.money(pace.perMonth)),
      NetWorthWords.far,
    ],
    Milestones(:final pace?) => [NetWorthWords.still(pace.months)],
    _ => const [NetWorthWords.young],
  };
}

/// The marks in the order they are passed, joined by a line in colour as
/// far as the net worth has come. With large text one under another.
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
    if (largeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final mark in marks) _MarkRow(mark)],
      );
    }
    // The part of the line before the mark at [i] and after it that has
    // been come along: the way to the next one is half after the mark
    // under it and half before its own.
    final next = m.reached.length;
    double before(int i) => i < next
        ? 1
        : i == next
        ? (way * 2 - 1).clamp(0, 1)
        : 0;
    double after(int i) => i < next - 1
        ? 1
        : i == next - 1
        ? (way * 2).clamp(0, 1)
        : 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, mark) in marks.indexed)
          Expanded(
            child: _MarkColumn(
              mark,
              before: i == 0 ? null : before(i),
              after: i == marks.length - 1 ? null : after(i),
            ),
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
    final filled = markOf(AppColors.accent);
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
          color: AppColors.paper,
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
  const _MarkColumn(this.mark, {required this.before, required this.after});

  final _Mark mark;

  /// How much of the half line on each side has been come along; null at
  /// an end, where there is none.
  final double? before;
  final double? after;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: mark.spoken,
    excludeSemantics: true,
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: _HalfLine(before)),
            _Dot(mark.kind),
            Expanded(child: _HalfLine(after)),
          ],
        ),
        const SizedBox(height: Space.s1),
        OneLine(
          mark.level,
          alignment: Alignment.center,
          style: mark.levelStyle,
        ),
        if (mark.under.isNotEmpty)
          OneLine(mark.under, alignment: Alignment.center, style: mutedCaption),
      ],
    ),
  );
}

/// With large text: a mark, its level and what stands under it, a row.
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
              child: Text(
                [mark.level, if (mark.under.isNotEmpty) mark.under].join('\n'),
                style: mark.levelStyle,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _HalfLine extends StatelessWidget {
  const _HalfLine(this.done);

  final double? done;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 4,
    child: switch (done) {
      null => null,
      final done => ColoredBox(
        color: AppColors.line,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: done,
          child: ColoredBox(color: markOf(AppColors.accent)),
        ),
      ),
    },
  );
}
