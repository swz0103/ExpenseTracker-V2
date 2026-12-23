import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/period_check.dart';
import '../model/words.dart';
import 'lottery_scope.dart';

/// The draw to come, on one card to tap: its day, and how many invoices
/// there are for it so far.
class NextDraw extends StatelessWidget {
  const NextDraw({
    super.key,
    required this.scope,
    required this.check,
    required this.onTap,
  });

  final LotteryScope scope;
  final PeriodCheck check;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final period = check.period;
    final invoices = check.invoices;
    return MergeSemantics(
      child: GroupBox(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s3,
        ),
        // One line: how long till then is said of the period itself, on
        // its own page.
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: Space.target - Space.s3 * 2,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            runAlignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.s3,
            children: [
              Text(
                LotteryWords.line([
                  LotteryWords.next,
                  if (invoices.isNotEmpty) LotteryWords.sheets(invoices.length),
                ]),
                style: const TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(LotteryWords.drawsOn(period.drawnOn), style: accentSmall),
            ],
          ),
        ),
      ),
    );
  }
}
