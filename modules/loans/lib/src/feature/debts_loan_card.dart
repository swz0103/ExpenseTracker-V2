import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/progress_words.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';
import 'loan_reading.dart';

/// How far a loan is paid back: a bar in the loans' own violet, and under
/// it the periods paid (or the share, without a count of them) and the
/// next payment. No bar without the amount taken out, and nothing at all
/// when none of it is known.
class LoanBar extends StatelessWidget {
  const LoanBar({
    super.key,
    required this.share,
    required this.reading,
    required this.shown,
  });

  /// How much of it is paid, 0 to 1; null when that is not known.
  final double? share;
  final LoanReading reading;
  final Shown shown;

  @override
  Widget build(BuildContext context) {
    final share = this.share;
    final paid =
        reading.periodsLine ??
        (share == null ? null : LoansWords.repaid(ratioWholePercent(share)));
    final next = reading.nextLine(shown.money);
    if (share == null && paid == null && next == null) {
      return const SizedBox.shrink();
    }
    final style = TextStyle(
      fontSize: TextSize.small,
      color: deepOf(ToolColors.loans),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.s2),
        if (share != null)
          LinearProgressIndicator(
            value: share,
            // Read once, as words and a percent: 已還 1%, not 1, 1%.
            semanticsLabel: ProgressWords.repaid,
            semanticsValue: ratioWholePercent(share),
            minHeight: Space.s2,
            borderRadius: BorderRadius.circular(Radii.full),
            color: markOf(ToolColors.loans),
            backgroundColor: trackOf(ToolColors.loans, 0.36),
          ),
        if (paid != null || next != null) ...[
          const SizedBox(height: Space.s1),
          // Apart at the two ends of a line, or on two when they do not
          // fit one.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: Space.s3,
            children: [
              if (paid != null) KeepFigures(child: Text(paid, style: style)),
              if (next != null)
                KeepFigures(
                  child: Text(
                    next,
                    semanticsLabel: reading.nextLine(_spoken),
                    style: style,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  String _spoken(int amount) => shown.spoken(amount, sense: AmountSense.plain);
}

/// A loan on 代墊與借貸: its name and what is left, how it is paid back,
/// and how far ([LoanBar]), on the loans' violet tint.
class DebtLoanCard extends StatelessWidget {
  const DebtLoanCard({
    super.key,
    required this.shown,
    required this.share,
    required this.reading,
    required this.onTap,
  });

  final Shown shown;

  /// How much of it is paid, 0 to 1; null when that is not known.
  final double? share;
  final LoanReading reading;
  final VoidCallback onTap;

  static const _name = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w800,
  );

  String _spoken(int amount) => shown.spoken(amount, sense: AmountSense.plain);

  /// How it is paid back, or, without the terms to say it, what was
  /// borrowed.
  String? _terms(String Function(int amount) money) =>
      reading.repayLine(money) ??
      switch (reading.loan.principal) {
        final principal? => LoansWords.borrowedAmount(money(principal)),
        null => null,
      };

  @override
  Widget build(BuildContext context) {
    const color = ToolColors.loans;
    final ink = deepOf(color);
    final share = this.share;
    final terms = _terms(shown.money);
    return ColorCard(
      color: color,
      radius: Radii.large,
      onTap: onTap,
      // Its name first, then what is owed, as a screen reader should say
      // it; the bar's share and the next payment last.
      label: LoansWords.said(reading.loan.name, [
        LoansWords.leftAmount(_spoken(reading.owed)),
        _terms(_spoken),
        if (share != null) LoansWords.repaid(ratioWholePercent(share)),
        reading.periodsLine,
        reading.nextLine(_spoken),
      ]),
      padding: const EdgeInsets.all(Space.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SquareIcon(Glyph.loan, color, size: IconTile.row),
              const SizedBox(width: Space.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _NameAndLeft(
                      name: reading.loan.name,
                      left: LoansWords.leftAmount(shown.money(reading.owed)),
                      ink: ink,
                    ),
                    if (terms != null)
                      KeepFigures(
                        child: Text(
                          terms,
                          style: TextStyle(
                            fontSize: TextSize.small,
                            color: ink,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          LoanBar(share: share, reading: reading, shown: shown),
        ],
      ),
    );
  }
}

/// A loan's name and, at the end of its line, what is left on it; under
/// the name when both do not fit whole.
class _NameAndLeft extends StatelessWidget {
  const _NameAndLeft({
    required this.name,
    required this.left,
    required this.ink,
  });

  final String name;
  final String left;
  final Color ink;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final title = DebtLoanCard._name.copyWith(color: ink);
      const figure = DebtLoanCard._name;
      final beside =
          wordsWidth(context, name, title) +
              Space.s2 +
              wordsWidth(context, left, figure) <=
          box.maxWidth;
      if (!beside) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WholeText(name, style: title),
            OneLine(left, style: figure),
          ],
        );
      }
      return Row(
        children: [
          Expanded(
            child: Text(name, maxLines: 1, softWrap: false, style: title),
          ),
          const SizedBox(width: Space.s2),
          Text(left, style: figure),
        ],
      );
    },
  );
}
