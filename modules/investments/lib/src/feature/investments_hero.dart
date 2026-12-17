import 'package:domain/investments.dart' show HoldingStatus, holdingStatus;
import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';

import 'package:domain/investments.dart' show Holding;

import 'investments_page_book.dart';
import '../model/words.dart';

/// 市值 big with today's move beside the label, and under a rule three
/// even columns, thin lines between: unrealized, realized, and the
/// yearly return, each a label, a figure and one short line.
class InvestHero extends StatelessWidget {
  const InvestHero({super.key, required this.book});

  final InvestmentsPageBook book;

  @override
  Widget build(BuildContext context) {
    final value = book.reads.marketValue;
    final cost = book.reads.costBasis;
    final gain = value - cost;
    final day = book.reads.dayChange;
    final rate = book.reads.returns.rate();
    final figures = [
      _HeroFigure(
        InvestWords.unrealized,
        book.orDots(signed(gain)),
        book.tone(gain),
        book.percent(gain, cost),
        spoken: book.spoken(gain, sense: AmountSense.gain),
      ),
      _HeroFigure(
        InvestWords.realizedHead,
        book.orDots(signed(book.reads.realizedGain)),
        book.tone(book.reads.realizedGain),
        InvestWords.soldShares,
        spoken: book.spoken(book.reads.realizedGain, sense: AmountSense.gain),
      ),
      _HeroFigure(
        InvestWords.yearly,
        rate == null ? '—' : book.yearly(rate),
        book.tone(rate ?? 0),
        switch (rate) {
          null => InvestWords.tooLittle,
          _ when book.reads.returns.leavesOutStarting =>
            InvestWords.withoutStarting,
          _ => InvestWords.withDividends,
        },
      ),
    ];
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SquareIcon(Glyph.pie, Palette.indigo, size: IconTile.small),
              const SizedBox(width: Space.s2),
              const Text(InvestWords.marketValue, style: accentLabel),
            ],
          ),
          const SizedBox(height: Space.s2),
          _valueAndDay(value, day),
          const Divider(height: 24, color: AppColors.accentRule),
          _HeroFigures(figures),
        ],
      ),
    );
  }

  /// The market value, and today's move beside it, or under it when both
  /// do not fit on a line, rather than either shrinking.
  Widget _valueAndDay(int value, int day) {
    final before = value - day;
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // A large book's eight digits shrink to the card, never
        // broken across lines (review 143 MED-2).
        OneLine(
          book.money(value),
          style: const TextStyle(
            fontSize: TextSize.big,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        // Shrunk to the card with large text rather than cut short.
        if (book.reads.quotedOn case final quoted?)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Pill(
              '${tradingDayWord(quoted, today: book.view.today)} '
              '${book.orDots(signed(day))}'
              '${before == 0 ? '' : ' · ${book.percent(day, before)}'}',
              amount: day,
              sense: AmountSense.market,
              hidden: book.view.amountsHidden,
              color: book.tone(day),
            ),
          ),
      ],
    );
  }
}

/// One of the hero's three figures: a label, the figure and one short line.
class _HeroFigure extends StatelessWidget {
  const _HeroFigure(
    this.label,
    this.figure,
    this.color,
    this.sub, {
    this.spoken,
  });

  final String label;
  final String figure;

  /// What a screen reader says for [figure]: its direction in words.
  final String? spoken;
  final Color color;
  final String sub;

  /// Its room on each side, which [_HeroFigures] reads too: a figure
  /// needs its width and this across.
  static const padding = EdgeInsets.symmetric(horizontal: Space.s2);

  @override
  Widget build(BuildContext context) {
    const note = mutedCaption;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OneLine(label, style: note),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              figure,
              semanticsLabel: spoken,
              style: _figureStyle.copyWith(color: color),
            ),
          ),
          OneLine(sub, style: note),
        ],
      ),
    );
  }
}

/// A hero figure as it is set.
const _figureStyle = TextStyle(
  fontSize: TextSize.title,
  fontWeight: FontWeight.w800,
);

/// The hero's figures as even columns with thin lines between; with the
/// phone's largest text, or a figure that would be shrunk below three
/// quarters to fit a third, as a large book's are (review 143), one under
/// another, each with the card's whole width.
class _HeroFigures extends StatelessWidget {
  const _HeroFigures(this.figures);

  final List<_HeroFigure> figures;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _laid(context, box.maxWidth));

  Widget _laid(BuildContext context, double width) {
    final third = width / figures.length - _HeroFigure.padding.horizontal;
    final cramped = figures.any(
      (f) =>
          wordsWidth(context, f.figure, _figureStyle) * FigureScale.beside >
          third,
    );
    if (cramped || textGrowth(context) > 1.6) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, figure) in figures.indexed) ...[
            if (i > 0) const Divider(height: 16, color: AppColors.accentRule),
            figure,
          ],
        ],
      );
    }
    const rule = VerticalDivider(
      width: 1,
      thickness: 1,
      color: AppColors.accentRule,
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, figure) in figures.indexed) ...[
            if (i > 0) rule,
            Expanded(child: figure),
          ],
        ],
      ),
    );
  }
}

/// A holding on the quote board: its name, then its code, shares and gain;
/// the close big and today's move on a solid block.
class HoldingRow extends StatelessWidget {
  const HoldingRow({
    super.key,
    required this.book,
    required this.held,
    required this.onTap,
  });

  final InvestmentsPageBook book;
  final Holding held;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quoted = book.reads.hasQuote(held.code);
    final before = held.value - held.change;
    final block = book.moveBlock(held.change);
    final perShare = held.shares == 0 ? 0.0 : held.change / held.shares;
    // A stock sold out shows what it made in all, as its own page does;
    // one held, what its shares gained.
    final gain = holdingStatus(held.shares) == HoldingStatus.soldOut
        ? held.made
        : held.gain;
    final code = held.name.isEmpty ? '' : '${held.code} · ';
    return QuoteRow(
      onTap: onTap,
      // Its name, as people call it (台積電, not 2330); the code under it,
      // as a broker's app lists it.
      title: held.name.isEmpty ? held.code : held.name,
      detail:
          code +
          InvestWords.sharesAndGain(
            book.shares(held.shares),
            book.orDots(signed(gain)),
          ),
      // Each figure said in its own place: the shares, then the gain with
      // its direction in words; 金額已隱藏 for each while amounts are
      // hidden, never the dots.
      spokenDetail:
          code +
          InvestWords.sharesAndGain(
            book.spokenShares(held.shares),
            book.spoken(gain, sense: AmountSense.gain),
          ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RowFigure(stockPrice(held.price)),
          const SizedBox(width: Space.s2),
          Container(
            width: Controls.changePill,
            padding: const EdgeInsets.symmetric(vertical: Space.s2),
            decoration: BoxDecoration(
              color: quoted ? block.fill : AppColors.surface,
              borderRadius: BorderRadius.circular(Radii.medium),
            ),
            child: Column(
              children: [
                Text(
                  !quoted || before == 0
                      ? '—'
                      : book.percent(held.change, before),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w800,
                    color: quoted ? block.ink : AppColors.muted,
                  ),
                ),
                if (quoted)
                  Text(
                    '${book.arrow(held.change)}${priceMove(perShare)}',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: TextSize.tiny, color: block.ink),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
