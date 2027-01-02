import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:core/time/utc_days.dart' show dayOf;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/number_pad.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:domain/investments.dart' show Holding;
import 'package:flutter/material.dart';

import '../model/words.dart';
import 'investments_page_book.dart';

/// The day of the close the holdings are valued at, as its move is
/// labelled: 今天 when it is today's, otherwise the day (10/8), as over a
/// weekend; null before any close.
String? closeDayWord(InvestmentsPageBook book) => switch (book.reads.quotedOn) {
  final day? when dayOf(day) == dayOf(book.view.today) => Words.today,
  final day? => formatMd(day),
  null => null,
};

/// The top of a holding's page, in the middle of the page itself: 現價 and
/// the day of the close, the price in large figures and how it moved that
/// day. A price no source has yet can be typed by hand here.
class HoldingPrice extends StatelessWidget {
  const HoldingPrice({
    super.key,
    required this.book,
    required this.held,
    required this.quoted,
  });

  final InvestmentsPageBook book;
  final Holding held;

  /// Whether a close was fetched for it, rather than its cost standing in.
  final bool quoted;

  /// The day of the price typed by hand that [held] is valued at; null
  /// when it is a close fetched, or the cost.
  DateTime? get _typed => book.reads.typedOn(held.code);

  bool get _foreign => book.reads.inForeignCurrency(held.code);

  /// Asks for a price and keeps it as the holding's, typed by hand.
  Future<void> _typePrice(BuildContext context) async {
    final quotes = book.reads.quotes;
    if (quotes == null) return;
    final text = await showNumberPad(
      context,
      title: InvestWords.typePrice,
      body: _foreign ? InvestWords.foreignPriceWhy : InvestWords.typePriceWhy,
      decimal: true,
      // A share's price has two decimals, a fund's unit four.
      formatters: [PlainNumberFormatter(whole: 7, decimals: 4)],
    );
    if (text == null || !context.mounted) return;
    final price = parseDecimal(text);
    if (price == null || !price.isFinite || price <= 0) {
      showNote(context, InvestWords.notAPrice);
      return;
    }
    await quotes.typeClose(held.code, price);
  }

  /// 現價, and where it is from: the close's day, or the day it was typed.
  String get _label {
    if (_typed case final day?) {
      return HoldingWords.priceFrom(InvestWords.typedOn(formatMd(day)));
    }
    return switch (book.reads.olderClose(held.code) ?? book.reads.quotedOn) {
      final day? when quoted => HoldingWords.priceFrom(
        InvestWords.closeOn(formatMd(day)),
      ),
      _ => HoldingWords.price,
    };
  }

  @override
  Widget build(BuildContext context) {
    final typed = _typed != null;
    final price = stockPrice(held.price);
    return Column(
      children: [
        const SizedBox(height: Space.s2),
        OneLine(
          _label,
          alignment: Alignment.center,
          textAlign: TextAlign.center,
          style: mutedSmall,
        ),
        OneLine(
          price,
          alignment: Alignment.center,
          textAlign: TextAlign.center,
          semanticsLabel: HoldingWords.priceSpoken(price),
          style: const TextStyle(
            fontSize: TextSize.big,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        if (!quoted && !typed)
          Sentence(
            _foreign ? InvestWords.foreignClose : InvestWords.noClose,
            style: mutedSmall,
          ),
        if ((!quoted || typed) && book.reads.quotes != null)
          TextButton(
            onPressed: () => _typePrice(context),
            child: const Text(InvestWords.typePrice),
          ),
        if (book.moveKnown(held.code)) ...[
          const SizedBox(height: Space.s1),
          _move(),
        ],
      ],
    );
  }

  /// How a share moved that day, on a tint of red up or green down: 今天
  /// ▲ 5.00 · +0.5%, read 今天 漲 5.00. Neither arrow, sign nor colour
  /// while amounts are hidden.
  Widget _move() {
    // The close's own move, whatever was bought since.
    final change = held.move;
    final before = held.price - change;
    final each = priceMove(change);
    final share = before <= 0 ? '—' : book.ratio(change / before);
    // The close's day is over the price already; 今天 is said again, for it
    // is what the move is of.
    final day = switch (closeDayWord(book)) {
      Words.today => '${Words.today} ',
      _ => '',
    };
    final hidden = book.view.amountsHidden;
    // A space that does not break: the arrow never on a line of its own.
    final arrow = change == 0 || hidden ? '' : '${book.arrow(change)}\u00A0';
    final said = change == 0 || hidden
        ? ''
        : change > 0
        ? '${Words.rise} '
        : '${Words.fall} ';
    return Semantics(
      label: '$day$said$each · $share',
      excludeSemantics: true,
      child: Pill(
        '$day$arrow$each · $share',
        tinted: true,
        color: book.tone(change),
      ),
    );
  }
}
