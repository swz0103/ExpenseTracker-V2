import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:design/spacing.dart';

import 'holding_dividend_card.dart';

import 'package:domain/investments.dart' show Holding;

import 'investments_page_book.dart';
import '../model/words.dart';

/// An amount as it is written while amounts are hidden.
final _dots = shownAmount(0, hidden: true);

/// A block of the holding's bento: a label, a big figure and a line or
/// two, on [color]'s tint.
class _Bento extends StatelessWidget {
  const _Bento({
    required this.color,
    required this.label,
    required this.value,
    required this.lines,
    this.amounts = const [],
    this.hidden = false,
    this.sense = AmountSense.signed,
  });

  final Color color;
  final String label;
  final String value;
  final List<String> lines;

  /// The amount with a sign in [value], then in each of [lines] (null
  /// for none), read out in words ([readOut]); hidden while [hidden],
  /// when other dots there are read 金額已隱藏 too, never as dots.
  final List<int?> amounts;
  final bool hidden;

  /// How [amounts] read: 賺／賠 for a gain, 漲／跌 for a move.
  final AmountSense sense;

  String? _said(String text, int i) => switch (amounts.elementAtOrNull(i)) {
    final a? => readOut(text, a, sense: sense, hidden: hidden),
    null when hidden => text.replaceAll(_dots, hiddenSpoken),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    return ColorCard(
      color: color,
      amount: 0.22,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s3,
        Space.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              semanticsLabel: _said(value, 0),
              style: _figureStyle,
            ),
          ),
          // A figure in a line never broken with large text, as a large
          // book's 成本 20,977,580 was (review 143).
          for (final (i, line) in lines.indexed)
            KeepFigures(
              child: Text(
                line,
                semanticsLabel: _said(line, i + 1),
                style: TextStyle(fontSize: TextSize.caption, color: ink),
              ),
            ),
        ],
      ),
    );
  }
}

/// A block's big figure as it is set.
const _figureStyle = TextStyle(
  fontSize: TextSize.large,
  fontWeight: FontWeight.w800,
);

/// What a block takes across besides its figure: its padding.
const _across = Space.s4 + Space.s3;

/// The holding's bento: what [held] made and what it is worth now side by
/// side, over its 股息.
Widget holdingBento(
  InvestmentsPageBook book,
  String code,
  Holding held,
  bool quoted,
) {
  // While amounts are hidden, neither the tint, the label nor a sign
  // tells whether the holding gained or lost (review 143 MED-1).
  final hidden = book.view.amountsHidden;
  final tone = hidden ? AppColors.faint : AppColors.ofMarket(held.gain);
  final figures = [book.orDots(signed(held.gain)), book.money(held.value)];
  final returns = book.reads.returns;
  final rate = returns.rate(code: code);
  final next = returns.nextDividend(code);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // One to a row when a large book's figures would be shrunk to fit
      // half the width (review 143).
      CardGrid(gap: 10, fit: FigureFit(figures, _figureStyle, across: _across), [
        _Bento(
          color: tone,
          label: hidden
              ? InvestWords.gainOrLoss
              : held.gain < 0
              ? InvestWords.lost
              : InvestWords.made,
          value: figures.first,
          amounts: [held.gain],
          sense: AmountSense.gain,
          hidden: hidden,
          lines: [
            '${book.percent(held.gain, held.cost)}'
                '${rate == null ? '' : InvestWords.yearlyAfter(book.yearly(rate))}',
          ],
        ),
        _Bento(
          color: AppColors.faint,
          label: InvestWords.worthNow,
          value: figures.last,
          lines: [
            InvestWords.sharesAndCost(
              book.shares(held.shares),
              book.money(held.cost),
            ),
            if (quoted) InvestWords.today(book.orDots(signed(held.change))),
          ],
          amounts: [null, null, if (quoted) held.change],
          sense: AmountSense.market,
          hidden: book.view.amountsHidden,
        ),
      ]),
      const SizedBox(height: Space.s2),
      HoldingDividendCard(
        book: book,
        total: held.dividends,
        next: next,
        months: returns.payingMonths(code),
        realized: held.realized,
      ),
    ],
  );
}
