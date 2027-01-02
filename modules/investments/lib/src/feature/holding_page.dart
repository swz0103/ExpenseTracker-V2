import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:domain/investments.dart'
    show Holding, HoldingStatus, holdingStatus;
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart'
    show Entry, EntryType, PastInvestment;
import 'package:shell/book.dart' show BookTopic, ShellNav;

import '../calc/past_drafts.dart' show pastTrade;
import '../calc/unsaid_split.dart';
import '../model/words.dart';
import 'holding_dividend_card.dart';
import 'holding_figures.dart';
import 'holding_price.dart';
import 'holding_price_chart.dart';
import 'holding_sold_out.dart';
import 'holding_split_note.dart';
import 'holding_trades.dart';
import 'investments_looks.dart';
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
    required this.looks,
  });

  final InvestmentsPageBook book;
  final ShellNav nav;
  final String code;
  final InvestmentsLooks looks;

  /// Opens the trade [e]: one of 過往投資 on its own sheet, as no record of
  /// it is in 紀錄.
  void _show(BuildContext context, Entry e) =>
      e.isPast ? PastScope(book, looks).open(context, e) : nav.showEntry(e);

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
              ..._holding(context, held, trades),
            ...holdingTrades(
              book: book,
              trades: trades,
              lots: sold ? const [] : book.reads.lotsOf(code),
              onOpen: (e) => _show(context, e),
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
  List<Widget> _holding(
    BuildContext context,
    Holding held,
    List<Entry> trades,
  ) {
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
        reshapedBy: (day) => book.reads.reshapedBy(code, day),
        under: (closes, splits) =>
            switch (unsaidSplit(closes, splits, trades)) {
              final split? when _heldBefore(split) > 0 => HoldingSplitNote(
                split: split,
                onSay: () => _saySplit(context, split),
              ),
              _ => null,
            },
      ),
      const SizedBox(height: Space.s1),
      HoldingFigures(
        book: book,
        held: held,
        average: average,
        quoted: book.moveKnown(code),
      ),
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

  /// The day before [split], whose trades were the last in the old shares:
  /// what it is dated, and the shares held then, as they were.
  static DateTime _eve(UnsaidSplit split) =>
      split.day.subtract(const Duration(days: 1));
  int _heldBefore(UnsaidSplit split) =>
      book.reads.sharesOn(code, _eve(split)) ~/
      (book.reads.reshapedBy(code, _eve(split)) ?? 1);

  /// Writes [split] as the person says it was: beside the past trades, with
  /// 復原, when all the shares from before it are theirs; else as a record
  /// of an account's, opened to be looked over and kept.
  void _saySplit(BuildContext context, UnsaidSplit split) {
    final day = _eve(split);
    final shares = _heldBefore(split) * (split.into - 1);
    if (!split.past) {
      _compose(EntryType.dividend, day: day, added: shares);
      return;
    }
    final scope = PastScope(book, looks);
    final undo = scope.keep(context, [
      pastTrade(
        id: scope.past.newId(),
        type: EntryType.dividend,
        code: code,
        shares: shares,
        day: day,
        undated: () => day,
        split: true,
      ),
    ]);
    if (undo != null) scope.tell(context, PastWords.added, undo);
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
        Expanded(
          child: ActionButton(
            icon: glyph,
            label: label,
            onTap: () => _compose(type),
          ),
        ),
      ],
    ],
  );

  /// Opens a new entry of this stock: of today, or a split on [day] that
  /// added [added] shares.
  void _compose(EntryType type, {DateTime? day, int added = 0}) => nav.compose(
    type: type,
    draft: Entry(
      id: '',
      date: day ?? book.view.today,
      type: type,
      amount: 0,
      account: book.reads.mainAccount,
      category: '',
      holding: code,
      shares: added,
      split: added > 0,
    ),
  );
}
