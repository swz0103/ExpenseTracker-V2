import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show amountIn, spokenAmount;
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show homeCode;

import '../calc/winning_numbers.dart';
import '../model/words.dart';

/// The numbers drawn for a period, each with what it pays: public
/// figures, so written out while amounts are hidden too.
class NumbersCard extends StatelessWidget {
  const NumbersCard(this.numbers, {super.key});

  final WinningNumbers numbers;

  @override
  Widget build(BuildContext context) => GroupBox(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(Prize.special, [numbers.special]),
        const SizedBox(height: Space.s3),
        _row(Prize.grand, [numbers.grand]),
        const SizedBox(height: Space.s3),
        _row(Prize.first, numbers.first),
        const SizedBox(height: Space.s3),
        const Text(LotteryWords.lowerPrizes, style: mutedCaption),
        Text(
          numbers.typed ? LotteryWords.typedNote : LotteryWords.official,
          style: mutedCaption,
        ),
      ],
    ),
  );

  Widget _row(Prize prize, List<String> drawn) => MergeSemantics(
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: Space.s3,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              LotteryWords.prizeName(prize),
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              amountIn(prize.pays, homeCode),
              semanticsLabel: spokenAmount(prize.pays),
              style: mutedSmall,
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final number in drawn)
              Text(
                number,
                style: const TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
