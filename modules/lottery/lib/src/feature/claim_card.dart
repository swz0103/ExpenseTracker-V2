import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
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
    final facts = [
      LotteryWords.claimWindow(period.claimFrom, period.claimUntil),
      LotteryWords.paper,
      LotteryWords.carrier,
      if (check.wins.any((win) => win.prize.isTaxed)) LotteryWords.tax,
      LotteryWords.onlyOne,
    ];
    return GroupBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, fact) in facts.indexed) ...[
            if (i > 0) const SizedBox(height: Space.s2),
            Text(fact, style: const TextStyle(fontSize: TextSize.small)),
          ],
        ],
      ),
    );
  }
}
