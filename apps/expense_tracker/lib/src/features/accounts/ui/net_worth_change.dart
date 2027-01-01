import 'package:design/design_system.dart';
import 'package:design/display/shown.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../../../core/ledger/services/worth_trend.dart';
import '../../../core/messages/net_worth_messages.dart';

/// The colour of a change of the net worth: up, down, or none.
Color movedColor(int change) => change == 0
    ? AppColors.muted
    : change > 0
    ? AppColors.positive
    : AppColors.negative;

/// 這段期間怎麼變的: what moved the net worth over the range, each part
/// with what it is, and their sum, which is the change at the top of the
/// page. The three every book has always show; the others only when they
/// moved something.
class WorthReasons extends StatelessWidget {
  const WorthReasons({
    super.key,
    required this.change,
    required this.over,
    required this.hidden,
  });

  final WorthChange change;

  /// The range in words: 近 1 個月.
  final String over;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final billedLater = change.instalments > 0;
    final parts = [
      (NetWorthWords.saved, NetWorthWords.savedNote, change.saved),
      (
        NetWorthWords.prices,
        change.unpriced > 0
            ? NetWorthWords.pricesUnknown(change.unpriced)
            : NetWorthWords.pricesNote,
        change.prices,
      ),
      (
        NetWorthWords.reconciled,
        NetWorthWords.reconciledNote,
        change.reconciled,
      ),
      for (final extra in [
        (NetWorthWords.exchange, NetWorthWords.exchangeNote, change.exchange),
        (
          billedLater
              ? NetWorthWords.instalments
              : NetWorthWords.instalmentsBilled,
          billedLater
              ? NetWorthWords.instalmentsNote
              : NetWorthWords.instalmentsBilledNote,
          change.instalments,
        ),
        (
          NetWorthWords.uncounted,
          NetWorthWords.uncountedNote,
          change.uncounted,
        ),
        (NetWorthWords.past, NetWorthWords.pastNote, change.past),
      ])
        if (extra.$3 != 0) extra,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(NetWorthWords.why),
        GroupBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, note, value) in parts) ...[
                _Reason(label: label, note: note, value: value, hidden: hidden),
                const SizedBox(height: Space.s3),
              ],
              const Divider(height: 1),
              const SizedBox(height: Space.s3),
              _Reason(
                label: NetWorthWords.sumOver(over),
                value: change.total,
                hidden: hidden,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One part: its name and, at the end of the line, what it moved; under
/// them what it is. The figure goes under the name when the phone's text
/// or a large book leave no room beside it.
class _Reason extends StatelessWidget {
  const _Reason({
    required this.label,
    required this.value,
    required this.hidden,
    this.note,
  });

  final String label;
  final String? note;
  final int value;
  final bool hidden;

  static const _name = TextStyle(
    fontSize: TextSize.body,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    final shown = Shown(hidden);
    final figure = shown.moneySigned(value);
    final style = TextStyle(
      fontSize: TextSize.title,
      fontWeight: FontWeight.w800,
      color: movedColor(value),
    );
    return MergeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final beside =
              wordsWidth(context, label, _name) +
                  wordsWidth(context, figure, style) +
                  Space.s3 <=
              box.maxWidth;
          final name = OneLine(label, style: _name);
          final amount = OneLine(
            figure,
            semanticsLabel: shown.spoken(value),
            style: style,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (beside)
                Row(
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: Space.s3),
                    amount,
                  ],
                )
              else ...[
                name,
                amount,
              ],
              if (note case final note?) Text(note, style: mutedSmall),
            ],
          );
        },
      ),
    );
  }
}
