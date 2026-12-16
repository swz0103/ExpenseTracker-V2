import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/progress_words.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart';

import '../model/debts_reads.dart';
import '../model/words.dart';

/// How much of a loan is paid, as a ring with the share in the middle.
class PaidRing extends StatelessWidget {
  const PaidRing({
    super.key,
    required this.share,
    required this.color,
    this.size = 64,
  });

  final double share;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CircularProgressIndicator(
          value: share,
          // Read once, as words and a percent: 已還 1%, not 1, 1%.
          semanticsLabel: ProgressWords.repaid,
          semanticsValue: ratioWholePercent(share),
          strokeWidth: size / 9,
          strokeCap: StrokeCap.round,
          color: markOf(color),
          backgroundColor: tintOf(color, 0.3),
        ),
        Center(
          child: Text(
            ratioWholePercent(share),
            semanticsLabel: '',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: size / 4,
              fontWeight: FontWeight.w800,
              color: deepOf(color),
            ),
          ),
        ),
      ],
    ),
  );
}

/// A loan: how much is paid as a ring, its name and amount taken out,
/// and what is left, on its colour's tint.
class DebtLoanCard extends StatelessWidget {
  const DebtLoanCard({
    super.key,
    required this.shown,
    required this.debts,
    required this.loan,
    required this.onTap,
  });

  final Shown shown;
  final DebtsReads debts;
  final BookAccount loan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final share = debts.paidShare(loan.id);
    final principal = loan.principal;
    final color = nameColor(loan.name);
    final ink = deepOf(color);
    final owed = shown.money(debts.owedOn(loan.id));
    // With large text what is left goes under the name: beside it, it
    // leaves 原借 400,000 no room on a small phone (review 128).
    final whole = largeText(context);
    final left = Column(
      crossAxisAlignment: whole
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          LoansWords.left,
          style: TextStyle(fontSize: TextSize.caption, color: ink),
        ),
        Text(
          owed,
          style: const TextStyle(
            fontSize: TextSize.heading,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
    return ColorCard(
      color: color,
      onTap: onTap,
      // Its name first, then what is owed, as a screen reader should say
      // it; the ring's share last.
      label: [
        loan.name,
        if (principal != null) LoansWords.borrowed(shown.money(principal)),
        '${LoansWords.left} $owed',
        if (share != null) LoansWords.repaid(ratioWholePercent(share)),
      ].join('，'),
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      child: Row(
        children: [
          if (share != null)
            PaidRing(share: share, color: color)
          else
            SquareIcon(Glyph.loan, color, size: 52),
          const SizedBox(width: Space.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WholeText(
                  loan.name,
                  style: TextStyle(
                    fontSize: TextSize.title,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                if (principal != null)
                  OneLine(
                    LoansWords.borrowed(shown.money(principal)),
                    style: TextStyle(fontSize: TextSize.small, color: ink),
                  ),
                if (whole) ...[const SizedBox(height: Space.s2), left],
              ],
            ),
          ),
          if (!whole) left,
        ],
      ),
    );
  }
}
