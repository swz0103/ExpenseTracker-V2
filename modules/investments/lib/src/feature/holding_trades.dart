import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/amount_text.dart' show AmountText;
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:domain/investments.dart' show Lot;
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart'
    show Entry, EntryType, PastInvestment;

import '../model/words.dart';
import 'holding_dividend_card.dart' show dividendColor;
import 'investments_page_book.dart';
import 'traded_price.dart';

/// The colours of a buy's and of a sale's row. A dividend's is
/// [dividendColor].
const buyColor = Palette.indigo;
const sellColor = Palette.brick;

/// 交易紀錄: each buy, sale and dividend of a holding, newest first, and
/// what was held from the start, as rows of the page's list, on one line
/// down their marks as the entries of an account are; none for a stock
/// without any.
List<Widget> holdingTrades({
  required InvestmentsPageBook book,
  required List<Entry> trades,
  required List<Lot> lots,
  required ValueChanged<Entry> onOpen,
}) {
  final shown = [...trades]..sort(book.reads.newestFirst);
  final opening = [
    for (final l in lots)
      if (l.isOpening) l,
  ];
  final count = shown.length + opening.length;
  if (count == 0) return const [];
  return [
    SectionTitle(
      InvestWords.trades,
      trailing: Text(
        InvestWords.inAll(countOf(count, CountUnit.entries)),
        style: mutedSmall,
      ),
    ),
    for (final (i, e) in shown.indexed)
      HoldingTradeRow.of(
        e,
        key: ValueKey(e.id),
        book: book,
        onOpen: onOpen,
        above: i > 0,
        below: i < count - 1,
      ),
    for (final (i, l) in opening.indexed)
      HoldingTradeRow.opening(
        l,
        book: book,
        above: shown.length + i > 0,
        below: shown.length + i < count - 1,
      ),
  ];
}

/// One trade: what it was and how many shares over its day and price, and
/// what reached or left the account, on the tint of its kind.
class HoldingTradeRow extends StatelessWidget {
  const HoldingTradeRow({
    super.key,
    required this.glyph,
    required this.color,
    required this.title,
    required this.spokenTitle,
    required this.detail,
    required this.spokenDetail,
    required this.amount,
    required this.spokenAmount,
    required this.amountColor,
    required this.above,
    required this.below,
    this.onTap,
  });

  /// The row of the trade [e]. While amounts are hidden its shares and
  /// price are dotted too: one times the other gives the amount back.
  factory HoldingTradeRow.of(
    Entry e, {
    Key? key,
    required InvestmentsPageBook book,
    required ValueChanged<Entry> onOpen,
    required bool above,
    required bool below,
  }) {
    final (glyph, color) = switch (e.type) {
      EntryType.sell => (Glyph.payout, sellColor),
      EntryType.dividend => (Glyph.dividend, dividendColor),
      _ => (Glyph.add, buyColor),
    };
    final kind = switch (e.type) {
      EntryType.buy => InvestWords.buy,
      EntryType.sell => InvestWords.sell,
      _ when e.isReduction => InvestWords.reduction,
      _ when e.split => PastWords.split,
      _ when e.shares > 0 => InvestWords.stockDividend,
      _ => Words.dividend,
    };
    final shares = e.shares.abs();
    String titled(String count) =>
        shares == 0 ? kind : HoldingWords.trade(kind, _shares(count));
    final day = switch (e) {
      _ when e.isUndated => PastWords.onPast(PastWords.undated),
      _ when e.isPast => PastWords.onPast(formatYMd(e.date)),
      _ => formatYMd(e.date),
    };
    final priced = shares != 0 && e.type != EntryType.dividend
        ? tradedPrice(e.price, amount: e.amount, shares: shares)
        : null;
    String dated(String price) =>
        priced == null ? day : HoldingWords.tradedAt(day, price);
    final hidden = book.view.amountsHidden;
    return HoldingTradeRow(
      key: key,
      glyph: glyph,
      color: color,
      title: titled(book.shares(shares)),
      spokenTitle: titled(book.spokenShares(shares)),
      detail: dated(book.orDots(priced ?? '')),
      spokenDetail: dated(hidden ? hiddenSpoken : priced ?? ''),
      // What reached or left the account, as the balances count it; what a
      // past trade came to, which moved no account.
      amount: book.orDots(signed(e.settlement)),
      spokenAmount: book.spoken(e.settlement),
      amountColor: switch (e.type) {
        EntryType.buy => AppColors.ink,
        EntryType.dividend => deepOf(dividendColor),
        _ => AppColors.positive,
      },
      above: above,
      below: below,
      onTap: () => onOpen(e),
    );
  }

  /// The row of shares held from before the book began, [lot], with what
  /// they cost: no trade to open.
  factory HoldingTradeRow.opening(
    Lot lot, {
    required InvestmentsPageBook book,
    required bool above,
    required bool below,
  }) => HoldingTradeRow(
    glyph: Glyph.add,
    color: buyColor,
    title: HoldingWords.trade(
      InvestWords.opening,
      _shares(book.shares(lot.shares)),
    ),
    spokenTitle: HoldingWords.trade(
      InvestWords.opening,
      _shares(book.spokenShares(lot.shares)),
    ),
    detail: HoldingWords.beforeBook,
    spokenDetail: HoldingWords.beforeBook,
    amount: InvestWords.cost(book.money(lot.cost)),
    spokenAmount: InvestWords.cost(
      book.spoken(lot.cost, sense: AmountSense.plain),
    ),
    amountColor: AppColors.ink,
    above: above,
    below: below,
  );

  static String _shares(String count) => InvestWords.sharesOf(count);

  final Glyph glyph;
  final Color color;
  final String title;
  final String spokenTitle;
  final String detail;
  final String spokenDetail;
  final String amount;
  final String spokenAmount;
  final Color amountColor;

  /// Whether the line down the marks goes on to the row before and after.
  final bool above;
  final bool below;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TimelineRecord.custom(
    leading: RoundIcon(glyph, color, size: IconTile.small),
    color: color,
    // The amount beside the words while both have room, and under them
    // when not, as with a large book's figures or large text: beside them
    // it leaves a day such as 2025/3/12 or a count such as 100 股 none.
    body: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.s2,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            OneLine(
              title,
              semanticsLabel: spokenTitle,
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            OneLine(detail, semanticsLabel: spokenDetail, style: mutedSmall),
          ],
        ),
        AmountText(
          amount,
          spoken: spokenAmount,
          style: TextStyle(
            fontSize: TextSize.title,
            fontWeight: FontWeight.w500,
            color: amountColor,
          ),
        ),
      ],
    ),
    amount: const SizedBox.shrink(),
    above: above,
    below: below,
    onTap: onTap,
  );
}
