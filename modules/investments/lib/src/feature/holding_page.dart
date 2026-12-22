import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:domain/investments.dart'
    show Holding, HoldingStatus, holdingStatus;
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry, EntryType;
import 'package:shell/book.dart' show BookTopic, ShellNav;

import '../model/words.dart';
import 'holding_dividend_card.dart';
import 'holding_figures.dart';
import 'holding_price.dart';
import 'holding_price_chart.dart';
import 'holding_sold_out.dart';
import 'holding_trades.dart';
import 'investments_page_book.dart';

/// One holding, on the page itself: its price and how it moved, its closes
/// as a line with the buys on it, what it is worth, made and cost, the
/// dividends it paid, the buttons that book a trade, and every trade of it.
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
        final sold =
            held == null || holdingStatus(held.shares) == HoldingStatus.soldOut;
        final ever = held ?? book.reads.everHeld(code);
        final trades = book.reads.tradesOf(code);
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: _header(ever),
          children: [
            if (sold)
              HoldingSoldOut(book: book, held: book.reads.everHeld(code))
            else
              ..._holding(held, trades),
            ...holdingTrades(
              book: book,
              trades: trades,
              lots: sold ? const [] : book.reads.lotsOf(code),
              onOpen: nav.showEntry,
            ),
          ],
        );
      },
    );
  }

  /// The stock's name over its code and kind; the code alone, over its
  /// kind, while its name is not known.
  Widget _header(Holding? stock) {
    final etf = book.reads.isEtf(code);
    final name = stock?.name ?? '';
    return name.isEmpty || name == code
        ? CenterHeader(
            code,
            sub: stock == null ? null : HoldingWords.kind(etf: etf),
            onBack: nav.back,
          )
        : CenterHeader(
            name,
            sub: HoldingWords.codeAndKind(code, etf: etf),
            onBack: nav.back,
          );
  }

  /// What the page shows over the trades of a stock still [held].
  List<Widget> _holding(Holding held, List<Entry> trades) {
    final quoted = book.reads.hasQuote(code);
    final average = held.shares == 0 ? 0.0 : held.cost / held.shares;
    final returns = book.reads.returns;
    return [
      HoldingPrice(book: book, held: held, quoted: quoted),
      const SizedBox(height: Space.s4),
      HoldingPriceChart(
        today: book.view.today,
        price: held.price,
        prices: book.reads.prices,
        hidden: book.view.amountsHidden,
        code: code,
        average: average,
        buys: [
          for (final e in trades)
            if (e.type == EntryType.buy && e.shares > 0) e,
        ],
        record: book.reads.record,
      ),
      const SizedBox(height: Space.s1),
      HoldingFigures(book: book, held: held, average: average, quoted: quoted),
      const SizedBox(height: Space.s1),
      HoldingDividendCard(
        book: book,
        total: held.dividends,
        next: returns.nextDividend(code),
        months: returns.payingMonths(code),
        realized: held.realized,
      ),
      const SizedBox(height: Space.s3),
      _actions(),
    ];
  }

  /// ＋ 買進, 賣出 and 記股息, each opening a new entry of this stock.
  Widget _actions() => Row(
    children: [
      for (final (i, (type, glyph, label)) in const [
        (EntryType.buy, Glyph.add, InvestWords.buy),
        (EntryType.sell, Glyph.payout, InvestWords.sell),
        (EntryType.dividend, Glyph.dividend, InvestWords.addDividend),
      ].indexed) ...[
        if (i > 0) const SizedBox(width: Space.s2),
        Expanded(child: _action(glyph, label, () => _compose(type))),
      ],
    ],
  );

  void _compose(EntryType type) => nav.compose(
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
  );

  /// One of the page's buttons, as an account's are: white, its mark over
  /// its word.
  Widget _action(Glyph glyph, String label, VoidCallback onTap) => GroupBox(
    color: AppColors.white,
    padding: const EdgeInsets.symmetric(
      vertical: Space.s2,
      horizontal: Space.s1,
    ),
    onTap: onTap,
    child: Column(
      children: [
        SquareIcon(glyph, AppColors.accent, size: IconTile.small),
        const SizedBox(height: Space.s1),
        OneLine(
          label,
          alignment: Alignment.center,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
