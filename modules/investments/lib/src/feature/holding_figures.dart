import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:domain/investments.dart' show Holding;
import 'package:flutter/material.dart';

import '../model/words.dart';
import 'holding_price.dart' show closeDayWord;
import 'investments_page_book.dart';

/// What a holding is worth, what it made and what a share of it cost, side
/// by side under its chart: 市值 with its shares and the day's change, 損益
/// with its size and yearly rate, 均價 with the cost in all.
class HoldingFigures extends StatelessWidget {
  const HoldingFigures({
    super.key,
    required this.book,
    required this.held,
    required this.average,
    required this.quoted,
  });

  final InvestmentsPageBook book;
  final Holding held;

  /// What a share held cost.
  final double average;

  /// Whether the latest day's close of it is kept: without one there is no
  /// day's change to tell (`InvestmentsPageBook.moveKnown`).
  final bool quoted;

  @override
  Widget build(BuildContext context) =>
      FigureColumns([_worth(), _gain(), _cost()]);

  FigureColumn _worth() {
    final day = closeDayWord(book) ?? Words.today;
    return FigureColumn(
      label: InvestWords.marketValue,
      value: book.money(held.value),
      spoken: book.spoken(held.value, sense: AmountSense.plain),
      lines: [
        (
          text: InvestWords.sharesOf(book.shares(held.shares)),
          spoken: InvestWords.sharesOf(book.spokenShares(held.shares)),
        ),
        if (quoted)
          (
            text: HoldingWords.moved(day, book.orDots(signed(held.change))),
            spoken: HoldingWords.moved(
              day,
              book.spoken(held.change, sense: AmountSense.market),
            ),
          ),
      ],
    );
  }

  /// While amounts are hidden, neither the colour, the arrow nor a sign
  /// tells whether the holding gained or lost (review 143 MED-1).
  FigureColumn _gain() {
    final gain = held.gain;
    final hidden = book.view.amountsHidden;
    final size = percentSize(gain, held.cost);
    final tells = !hidden && gain != 0;
    final rate = book.reads.returns.rate(code: held.code);
    return FigureColumn(
      label: HoldingWords.gain,
      value: book.orDots(signed(gain)),
      spoken: book.spoken(gain, sense: AmountSense.gain),
      color: tells ? AppColors.ofMarket(gain) : null,
      lines: [
        (
          text: tells ? '${book.arrow(gain)}\u00A0$size' : size,
          spoken: tells
              ? '${gain > 0 ? Words.earned : Words.lost} $size'
              : null,
        ),
        if (rate != null)
          (text: HoldingWords.yearly(book.yearly(rate)), spoken: null),
      ],
    );
  }

  FigureColumn _cost() {
    final each = stockPrice(average);
    return FigureColumn(
      label: ChartWords.average,
      value: book.orDots(each),
      spoken: book.view.amountsHidden
          ? hiddenSpoken
          : HoldingWords.priceSpoken(each),
      lines: [
        (
          text: InvestWords.cost(book.money(held.cost)),
          spoken: InvestWords.cost(
            book.spoken(held.cost, sense: AmountSense.plain),
          ),
        ),
      ],
    );
  }
}
