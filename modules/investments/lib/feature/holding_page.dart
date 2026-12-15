import 'package:domain/investments.dart' show HoldingStatus, holdingStatus;
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import 'package:design/display/amount_text.dart' show AmountText;
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../calc/returns.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'holding_bento.dart';
import 'holding_price_chart.dart';

import 'package:design/words/status_words.dart';
import 'package:domain/investments.dart' show Holding, Lot;
import 'package:ledger_entries/model.dart' show Entry, EntryType;
import 'package:shell/book.dart' show BookTopic, ShellNav;

import 'investments_page_book.dart';
import '../model/words.dart';

/// One holding: its market value and profit, today's move and the
/// dividends it paid, the lots still held against what they are worth
/// now, and every trade of it.
class HoldingPage extends StatelessWidget {
  const HoldingPage({
    super.key,
    required this.book,
    required this.nav,
    required this.code,
  });

  final InvestmentsPageBook book;
  final ShellNav nav;
  final String code;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The holding's trades and lots, and its quotes.
      listenable: book.view.watch(const {
        BookTopic.entries,
        BookTopic.accounts,
        BookTopic.market,
      }),
      builder: (context, _) {
        final held = book.reads.holding(code);
        final trades = book.reads.tradesOf(code);
        if (held == null ||
            holdingStatus(held.shares) == HoldingStatus.soldOut) {
          return HeadedList(
            padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
            header: CenterHeader(code, onBack: nav.back),
            children: [
              _SoldOut(book: book, code: code),
              _TradeBoard(book: book, nav: nav, trades: trades, lots: const []),
            ],
          );
        }
        final quoted = book.reads.hasQuote(code);
        final lots = book.reads.lotsOf(code);
        final average = held.shares == 0 ? 0 : held.cost / held.shares;
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: CenterHeader('${held.name} $code', onBack: nav.back),
          children: [
            _PriceCard(book: book, held: held, quoted: quoted),
            const SizedBox(height: Space.s3),
            HoldingPriceChart(
              today: book.view.today,
              price: book.reads.holding(code)?.price,
              prices: book.reads.prices,
              hidden: book.view.amountsHidden,
              code: code,
              average: average.toDouble(),
              buys: [
                for (final e in trades)
                  if (e.type == EntryType.buy && e.shares > 0) e,
              ],
            ),
            const SizedBox(height: Space.s3),
            Builder(
              builder: (context) => holdingBento(book, code, held, quoted),
            ),
            const SizedBox(height: Space.s3),
            _tradeButtons(),
            _TradeBoard(book: book, nav: nav, trades: trades, lots: lots),
          ],
        );
      },
    );
  }

  /// ＋ 買進, 賣出 and 記股息, each opening a new entry of this stock.
  Widget _tradeButtons() => Row(
    children: [
      for (final (i, (type, label, color)) in const [
        (EntryType.buy, InvestWords.addBuy, _buyColor),
        (EntryType.sell, InvestWords.sell, _sellColor),
        (EntryType.dividend, InvestWords.addDividend, _dividendColor),
      ].indexed) ...[
        if (i > 0) const SizedBox(width: Space.s2),
        Expanded(
          child: PanelButton(
            label,
            onTap: () => nav.compose(
              type: type,
              draft: Entry(
                id: '',
                date: book.view.today,
                type: type,
                amount: 0,
                account: book.reads.mainAccount,
                category: '',
                holding: code,
              ),
            ),
            color: color,
            tinted: true,
          ),
        ),
      ],
    ],
  );
}

const _buyColor = Palette.indigo;
const _sellColor = Palette.brick;
const _dividendColor = Palette.gold;

/// 股息 on its gold tint: the total, when the next one is due and about
/// how much, and the twelve months with those it pays in filled.
class HoldingDividendCard extends StatelessWidget {
  const HoldingDividendCard({
    super.key,
    required this.book,
    required this.total,
    required this.next,
    required this.months,
    required this.realized,
  });

  final InvestmentsPageBook book;
  final int total;
  final DividendGuess? next;
  final List<int> months;
  final int realized;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(_dividendColor);
    return ColorCard(
      color: _dividendColor,
      amount: 0.22,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s4,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _totalAndNext(ink),
          if (realized != 0)
            AmountText.within(
              InvestWords.realized(book.orDots(signed(realized))),
              realized,
              hidden: book.view.amountsHidden,
              style: TextStyle(fontSize: TextSize.caption, color: ink),
            ),
          if (months.isNotEmpty) ...[
            const SizedBox(height: Space.s2),
            _payingMonths(),
          ],
        ],
      ),
    );
  }

  /// The dividends paid in all, and when the next is due and about how
  /// much, in [ink].
  Widget _totalAndNext(Color ink) {
    final coming = next;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                Words.dividend,
                style: TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              Text(
                book.money(total),
                style: const TextStyle(
                  fontSize: TextSize.large,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        if (coming != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                InvestWords.nextIn(coming.month.month),
                style: TextStyle(fontSize: TextSize.caption, color: ink),
              ),
              Text(
                // Exception to amounts with their currency: a guess, not
                // an entry, and the dividend card is in NT\$ throughout
                // (its total and 已實現 too).
                InvestWords.about(book.money(coming.amount)),
                style: TextStyle(fontSize: TextSize.caption, color: ink),
              ),
            ],
          ),
      ],
    );
  }

  /// The twelve months, those it pays in filled.
  Widget _payingMonths() => Semantics(
    label: InvestWords.payingMonths(months),
    child: ExcludeSemantics(
      child: Row(
        children: [
          for (var m = 1; m <= 12; m++) ...[
            if (m > 1) const SizedBox(width: Space.s1),
            Expanded(
              child: Container(
                height: 12,
                decoration: BoxDecoration(
                  color: months.contains(m)
                      ? _dividendColor
                      : AppColors.white.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(Radii.extraSmall),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// 交易紀錄 on a white board: each buy, sale and dividend with its date,
/// shares and price, and what was held from the start, newest first.
class _TradeBoard extends StatelessWidget {
  const _TradeBoard({
    required this.book,
    required this.nav,
    required this.trades,
    required this.lots,
  });

  final InvestmentsPageBook book;
  final ShellNav nav;
  final List<Entry> trades;
  final List<Lot> lots;

  @override
  Widget build(BuildContext context) {
    final opening = [
      for (final l in lots)
        if (l.isOpening) l,
    ];
    final shown = [...trades]..sort(book.reads.newestFirst);
    final count = shown.length + opening.length;
    if (count == 0) return const SizedBox.shrink();
    String day(DateTime d) => formatYMd(d);
    final rows = <Widget>[
      for (final e in shown)
        _TradeRow(
          glyph: switch (e.type) {
            EntryType.sell => Glyph.payout,
            EntryType.dividend => Glyph.dividend,
            _ => Glyph.add,
          },
          color: switch (e.type) {
            EntryType.sell => _sellColor,
            EntryType.dividend => _dividendColor,
            _ => _buyColor,
          },
          title: switch (e.type) {
            EntryType.buy => InvestWords.buy,
            EntryType.sell => InvestWords.sell,
            _ when e.isReduction => InvestWords.reduction,
            _ when e.shares > 0 => InvestWords.stockDividend,
            _ => Words.dividend,
          },
          when: e.type == EntryType.dividend ? formatMd(e.date) : day(e.date),
          detail: e.shares != 0 && e.type != EntryType.dividend
              // Dotted while 隱藏金額 is on: shares times price give the
              // amount back (review 108, R108-7).
              ? InvestWords.sharesAt(
                  book.shares(e.shares),
                  book.orDots(_price(e.amount / e.shares.abs())),
                )
              : e.shares != 0
              ? InvestWords.sharesOf(book.shares(e.shares.abs()))
              : null,
          // What reached or left the account, as the balances count it.
          amount: book.orDots(signed(e.settlement)),
          spoken: book.spoken(e.settlement),
          amountColor: e.type == EntryType.buy
              ? AppColors.ink
              : AppColors.positive,
          onTap: () => nav.showEntry(e),
        ),
      for (final l in opening)
        _TradeRow(
          glyph: Glyph.add,
          color: _buyColor,
          title: InvestWords.opening,
          when: '',
          detail: InvestWords.sharesOf(book.shares(l.shares)),
          amount: InvestWords.cost(book.money(l.cost)),
          amountColor: AppColors.ink,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.s5),
        TitleRow(
          InvestWords.trades,
          trailing: Text(
            InvestWords.inAll(countOf(count, CountUnit.entries)),
            style: mutedSmall,
          ),
        ),
        QuoteBoard([
          for (final (i, row) in rows.indexed)
            Container(decoration: i == 0 ? null : ruleAbove, child: row),
        ]),
      ],
    );
  }

  static String _price(double p) => stockPrice(p);
}

class _TradeRow extends StatelessWidget {
  const _TradeRow({
    required this.glyph,
    required this.color,
    required this.title,
    required this.when,
    required this.detail,
    required this.amount,
    this.spoken,
    required this.amountColor,
    this.onTap,
  });

  final Glyph glyph;
  final Color color;
  final String title;
  final String when;
  final String? detail;
  final String amount;

  /// What a screen reader says for [amount]: its direction in words.
  final String? spoken;
  final Color amountColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final line = detail;
    // With large text the title and its day take more lines, not 「買…」,
    // and the amount goes under them: beside them it leaves a day such
    // as 2025/3/12 or a count such as 100 股 no room (review 128).
    final whole = largeText(context);
    final figure = Text(
      amount,
      semanticsLabel: spoken,
      style: TextStyle(
        fontSize: TextSize.title,
        fontWeight: FontWeight.w800,
        color: amountColor,
      ),
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s3,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tintOf(color, 0.22),
                borderRadius: BorderRadius.circular(Radii.large),
              ),
              child: GlyphIcon(glyph, size: 20, color: deepOf(color)),
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KeepFigures(
                    child: Text.rich(
                      maxLines: whole ? null : 1,
                      overflow: whole ? null : TextOverflow.ellipsis,
                      TextSpan(
                        text: title,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                        children: [
                          if (when.isNotEmpty)
                            TextSpan(
                              text: '  $when',
                              style: const TextStyle(
                                fontWeight: FontWeight.w400,
                                color: AppColors.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (line != null) OneLine(line, style: mutedSmall),
                  if (whole) figure,
                ],
              ),
            ),
            if (!whole) ...[const SizedBox(width: Space.s2), figure],
          ],
        ),
      ),
    );
  }
}

/// A stock no longer held: 已賣光, what it made in all ([Holding.made],
/// as the investments hero counts it: an opening position's cost and a
/// reduction's cash included), and under it the realised part and the
/// dividends it paid.
class _SoldOut extends StatelessWidget {
  const _SoldOut({required this.book, required this.code});

  final InvestmentsPageBook book;
  final String code;

  @override
  Widget build(BuildContext context) {
    final held = book.reads.everHeld(code);
    final settled = held?.realized ?? 0;
    final dividends = held?.dividends ?? 0;
    final made = held?.made ?? 0;
    return HeroCard(
      margin: const EdgeInsets.only(bottom: Space.s3),
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s4,
        Space.s5,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            StatusWords.soldOut,
            style: const TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w800,
              color: AppColors.accent,
            ),
          ),
          Text(
            book.orDots(signed(made)),
            semanticsLabel: book.spoken(made, sense: AmountSense.gain),
            style: TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
              color: book.tone(made),
            ),
          ),
          Text(
            InvestWords.realized(book.orDots(signed(settled))) +
                (dividends == 0
                    ? ''
                    : InvestWords.dividendsAfter(book.money(dividends))),
            style: mutedSmall,
          ),
        ],
      ),
    );
  }
}

/// The close in big figures with today's move on a solid block.
class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.book,
    required this.held,
    required this.quoted,
  });

  final InvestmentsPageBook book;
  final Holding held;
  final bool quoted;

  @override
  Widget build(BuildContext context) {
    final up = held.change >= 0;
    final tone = up ? AppColors.rise : AppColors.fall;
    final before = held.value - held.change;
    final perShare = held.shares == 0 ? 0.0 : held.change / held.shares;
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stockPrice(held.price),
                  style: const TextStyle(
                    fontSize: TextSize.big,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (!quoted)
                  const Text(InvestWords.noClose, style: mutedSmall)
                else if (book.reads.quotedOn case final d?)
                  Text(InvestWords.closeOn(formatMd(d)), style: mutedSmall),
              ],
            ),
          ),
          if (quoted)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.s3,
                vertical: Space.s2,
              ),
              decoration: BoxDecoration(
                color: chosenFill(tone),
                borderRadius: BorderRadius.circular(Radii.large),
              ),
              child: Column(
                children: [
                  Text(
                    before == 0 ? '—' : percentOf(held.change, before),
                    style: TextStyle(
                      fontSize: TextSize.title,
                      fontWeight: FontWeight.w800,
                      color: chosenInk(tone),
                    ),
                  ),
                  Text(
                    // A space that does not break: the arrow never on a
                    // line of its own (review 143 MED-2).
                    '${up ? '▲' : '▼'}\u00A0${priceMove(perShare)}',
                    style: TextStyle(
                      fontSize: TextSize.caption,
                      color: chosenInk(tone),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
