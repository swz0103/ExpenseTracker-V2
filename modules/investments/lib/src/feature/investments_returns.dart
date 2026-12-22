import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/dividend_outlook.dart';
import '../model/words.dart';
import 'dividend_bars.dart';
import 'dividend_timeline.dart';
import 'investments_page_book.dart';

/// 股息 on 投資: what a year from today is expected to bring, large and in
/// gold, with a month's part of it and what has come; what each holding
/// brings as a bar; then the months it comes in. Guessed from the past
/// year's dividends and the shares held now, which it says.
class InvestReturns extends StatelessWidget {
  const InvestReturns({super.key, required this.book});

  final InvestmentsPageBook book;

  @override
  Widget build(BuildContext context) {
    final outlook = DividendOutlook.of(
      book.reads.returns.expectedDividends(),
      book.view.today,
    );
    final names = book.shortNames();
    final none = outlook.paying.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!none) _yearAhead(outlook.total),
        _figures(none ? null : outlook.monthly),
        if (none)
          const Padding(
            padding: EdgeInsets.only(top: Space.s4),
            child: EmptyState(
              glyph: Glyph.dividend,
              color: Palette.gold,
              message: InvestWords.noOutlook,
            ),
          )
        else ...[
          const SectionTitle(ListWords.byHolding),
          DividendBars(book: book, outlook: outlook, names: names),
          const SectionTitle(ListWords.comingUp),
          DividendTimeline(book: book, outlook: outlook, names: names),
          const Padding(
            padding: EdgeInsets.only(top: Space.s2),
            child: Text(InvestWords.guessNote, style: mutedSmall),
          ),
        ],
      ],
    );
  }

  Widget _yearAhead(int total) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Column(
        children: [
          const OneLine(
            ListWords.yearAhead,
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
          OneLine(
            about(book.money(total)),
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            semanticsLabel: about(book.spoken(total, sense: AmountSense.plain)),
            style: const TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
              height: 1.15,
              color: AppColors.goldText,
            ),
          ),
        ],
      ),
    ),
  );

  /// 每月約 when a year's dividends are expected, 今年已領 with this
  /// month's part of it, and every dividend so far.
  Widget _figures(int? monthly) => FigureColumns([
    if (monthly != null) _figure(ListWords.eachMonth, monthly),
    _figure(
      ListWords.thisYear,
      book.dividendsThisYear,
      sub: ListWords.thisMonth(book.money(book.dividendsThisMonth)),
    ),
    _figure(ListWords.everPaid, book.reads.dividendsPaid),
  ]);

  FigureColumn _figure(String label, int amount, {String? sub}) => FigureColumn(
    label: label,
    value: book.money(amount),
    spoken: book.spoken(amount, sense: AmountSense.plain),
    sub: sub,
  );
}
