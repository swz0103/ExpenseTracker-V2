import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/period_check.dart';
import '../model/words.dart';
import 'lottery_scope.dart';

/// The draw to come, on one card to tap: its day, how long till then, and
/// the invoices there are for it so far.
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
    final days = period.drawnOn.difference(scope.today).inDays;
    final invoices = check.invoices;
    return MergeSemantics(
      child: GroupBox(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Space.s3,
              children: [
                Text(
                  LotteryWords.nextDraw(period),
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  LotteryWords.line([
                    LotteryWords.drawsOn(period.drawnOn),
                    LotteryWords.inDays(days),
                  ]),
                  style: accentSmall,
                ),
              ],
            ),
            const SizedBox(height: Space.half),
            Text(
              invoices.isEmpty
                  ? LotteryWords.noneYet
                  : collectedWords(scope, invoices),
              semanticsLabel: invoices.isEmpty
                  ? null
                  : collectedWords(scope, invoices, spoken: true),
              style: mutedSmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// How many [invoices] there are and what was spent on them, as written
/// or as [spoken].
String collectedWords(
  LotteryScope scope,
  List<LotteryInvoice> invoices, {
  bool spoken = false,
}) {
  final sum = invoices.fold(0, (sum, i) => sum + i.spent);
  return LotteryWords.collected(
    invoices.length,
    spoken ? scope.spoken(sum) : scope.money(sum),
  );
}
