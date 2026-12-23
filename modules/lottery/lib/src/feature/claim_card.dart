import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/period_check.dart';
import '../model/words.dart';

/// 怎麼領: when, where with a paper invoice, how with one on a carrier,
/// and what the prizes won here come under: tax, and one prize to an
/// invoice.
class ClaimCard extends StatelessWidget {
  const ClaimCard(this.check, {super.key});

  /// The period, with an invoice in it that won.
  final PeriodCheck check;

  @override
  Widget build(BuildContext context) {
    final period = check.period;
    return GroupBox(
      child: Sections([
        _Fact(
          Glyph.calendar,
          LotteryWords.claimWhen,
          LotteryWords.claimWindow(period.claimFrom, period.claimUntil),
        ),
        const _Fact(Glyph.receipt, LotteryWords.paperHead, LotteryWords.paper),
        const _Fact(
          Glyph.phone,
          LotteryWords.carrierHead,
          LotteryWords.carrier,
        ),
        if (check.wins.any((win) => win.prize.isTaxed))
          const _Fact(Glyph.tax, LotteryWords.taxHead, LotteryWords.tax),
        const _Fact(
          Glyph.trophy,
          LotteryWords.severalHead,
          LotteryWords.onlyOne,
        ),
      ], gap: Space.s3),
    );
  }
}

/// One thing to know: its mark, what it is about, and what there is to
/// say of it.
class _Fact extends StatelessWidget {
  const _Fact(this.glyph, this.head, this.said);

  final Glyph glyph;
  final String head;
  final String said;

  static const _mark = 18.0;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlyphIcon(glyph, size: _mark, color: deepOf(ToolColors.lottery)),
        const SizedBox(width: Space.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                head,
                style: const TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(said, style: mutedSmall),
            ],
          ),
        ),
      ],
    ),
  );
}
