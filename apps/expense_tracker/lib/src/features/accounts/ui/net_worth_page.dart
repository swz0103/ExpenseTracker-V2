import 'dart:math' as math;

import 'package:core/time/utc_days.dart' show monthsAfter;
import 'package:design/charts/trend_line.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../../../core/ledger/services/worth_trend.dart';
import '../../../core/messages/net_worth_messages.dart';
import '../model/account_settings.dart';
import '../model/milestones.dart';
import 'account_trend.dart' show TrendRange;
import 'net_worth_change.dart';
import 'net_worth_milestones.dart';
import 'net_worth_parts.dart';

/// 淨資產, opened from its card on 帳戶: what everything comes to and how
/// it moved over the range picked, as a line with the next milestone over
/// it; the ruler of milestones; why it moved, in parts that add up to the
/// change; and what it is made of.
class NetWorthPage extends StatefulWidget {
  const NetWorthPage({
    super.key,
    required this.trend,
    required this.hidden,
    required this.onBack,
    this.settings,
  });

  final WorthTrend trend;

  /// Whether amounts are hidden: the line stays, its figures are dots.
  final bool hidden;
  final VoidCallback onBack;

  /// How far apart the milestones are; null in the preview, which keeps
  /// it for as long as the page is open.
  final AccountSettings? settings;

  @override
  State<NetWorthPage> createState() => _NetWorthPageState();
}

class _NetWorthPageState extends State<NetWorthPage> {
  var _range = TrendRange.month1;
  late final _settings = widget.settings ?? AccountSettings();

  WorthTrend get _trend => widget.trend;

  DateTime get _from => switch (_range.months) {
    final months? => monthsAfter(_trend.today, -months),
    null => _trend.start,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _settings.watch(const {AccountTopic.milestones}),
    builder: (context, _) {
      final period = _trend.since(_from);
      final milestones = Milestones.of(
        step: _settings.milestoneStep,
        history: _trend.months,
        pace: _trend.pace,
      );
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s3, 0, Space.s5, Space.s8),
        header: CenterHeader(Words.netWorth, onBack: widget.onBack),
        children: [
          Padding(
            // The header's arrow stands further out than the page's words.
            padding: const EdgeInsets.only(left: Space.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Total(
                  period: period,
                  over: _range.over,
                  hidden: widget.hidden,
                ),
                const SizedBox(height: Space.s3),
                _Line(
                  period: period,
                  over: _range.over,
                  next: milestones.next,
                  hidden: widget.hidden,
                ),
                const SizedBox(height: Space.s2),
                Segments(
                  labels: [for (final r in TrendRange.values) r.label],
                  selected: _range.index,
                  onChanged: (i) =>
                      setState(() => _range = TrendRange.values[i]),
                ),
                MilestoneRuler(
                  milestones: milestones,
                  hidden: widget.hidden,
                  onStep: _settings.setMilestoneStep,
                ),
                WorthReasons(
                  change: period.change,
                  over: _range.over,
                  hidden: widget.hidden,
                ),
                WorthParts(
                  period: period,
                  over: _range.over,
                  hidden: widget.hidden,
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// What everything comes to, in the middle, and how much it moved.
class _Total extends StatelessWidget {
  const _Total({
    required this.period,
    required this.over,
    required this.hidden,
  });

  final WorthPeriod period;
  final String over;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final shown = Shown(hidden);
    final net = period.now.net;
    final moved = period.moved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.s2),
        const Text(
          NetWorthWords.total,
          textAlign: TextAlign.center,
          style: accentLabel,
        ),
        OneLine(
          shown.money(net),
          alignment: Alignment.center,
          textAlign: TextAlign.center,
          semanticsLabel: shown.spoken(net, sense: AmountSense.plain),
          style: TextStyle(
            fontSize: TextSize.big,
            fontWeight: FontWeight.w800,
            height: 1.15,
            color: AppColors.ofBalance(net),
          ),
        ),
        const SizedBox(height: Space.s2),
        Center(
          child: Semantics(
            label: '$over ${shown.spoken(moved)}',
            excludeSemantics: true,
            // Nine digits at twice the text are a little wider than a small
            // phone.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Pill(
                '$over ${shown.moneySigned(moved)}',
                tinted: true,
                color: movedColor(moved),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The net worth over the range on a light grid, the next milestone
/// dashed above it.
class _Line extends StatelessWidget {
  const _Line({
    required this.period,
    required this.over,
    required this.next,
    required this.hidden,
  });

  final WorthPeriod period;
  final String over;

  /// The next milestone's level.
  final int next;
  final bool hidden;

  /// How much a milestone over a still line may stretch the chart: 每 5
  /// 萬, three lines of it.
  static const _room = 150000;

  @override
  Widget build(BuildContext context) {
    final shown = Shown(hidden);
    final values = [for (final p in period.points) p.value];
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    // One far above would press the line flat against the bottom: the
    // ruler under it says how far it is. One passed in the range and lost
    // again is drawn where the line went through it.
    final near = next - high <= math.max(_room, (high - low) * 3);
    final color = markOf(AppColors.accent);
    String said(int value) => shown.spoken(value, sense: AmountSense.plain);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrendLine(
          points: period.points,
          color: color,
          step: gridStep(low, near ? math.max(high, next) : high),
          goal: near ? next : null,
          hidden: hidden,
          height: 200,
          spoken: NetWorthWords.line(
            range: over,
            from: said(values.first),
            to: said(values.last),
            high: said(high),
            low: said(low),
          ),
        ),
        if (near)
          Padding(
            padding: const EdgeInsets.only(top: Space.s1),
            child: Center(
              child: LegendKey(
                AppColors.accent,
                NetWorthWords.nextIs(shown.orDots(milestoneText(next))),
                dashed: true,
              ),
            ),
          ),
      ],
    );
  }
}

/// How far apart the chart's lines are from [low] to [high]: 5 萬, less on
/// a line that moves little and more on one that moves much, so there are
/// a few of them and each stands on a round figure.
int gridStep(int low, int high) {
  const most = 5;
  final span = high - low;
  // Under 1,000 two lines would be written the same: 44.1萬.
  for (var unit = 1000; ; unit *= 10) {
    for (final times in const [1, 2, 5]) {
      if (span <= unit * times * most) return unit * times;
    }
  }
}
