import 'dart:math' as math;

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../calc/holding_shares.dart';
import '../model/words.dart';
import 'investments_page_book.dart';
import 'share_ring.dart';

/// The head of 投資, on no card: what is held as a ring with its worth in
/// the middle and a key beside it, how it moved on the last trading day,
/// then 未實現, 已實現 and 年化 side by side.
class InvestHero extends StatelessWidget {
  const InvestHero({super.key, required this.book, required this.onOthers});

  final InvestmentsPageBook book;

  /// Shows every holding, from the smaller ones the ring has together.
  final VoidCallback onOthers;

  static const _inRing = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );

  static const _alone = TextStyle(
    fontSize: TextSize.big,
    fontWeight: FontWeight.w800,
    height: 1.15,
  );

  @override
  Widget build(BuildContext context) {
    final shares = holdingShares(book.held);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.s2),
        if (shares.isEmpty)
          _worth(_alone)
        else
          LayoutBuilder(
            builder: (context, box) => _ring(context, box.maxWidth, shares),
          ),
        if (book.reads.quotedOn case final quoted?) ...[
          const SizedBox(height: Space.s2),
          Center(child: _day(quoted)),
          if (book.reads.lateCloses case final late && > 0)
            OneLine(
              Words.closesLate(countOf(late, CountUnit.stocks)),
              alignment: Alignment.center,
              textAlign: TextAlign.center,
              style: mutedSmall,
            ),
        ],
        _figures(),
      ],
    );
  }

  /// The ring and its key, side by side; one under another with large
  /// text, or when long names leave the ring too little room. The worth
  /// stands in the ring, or over it when it would be shrunk to fit, as a
  /// large book's is.
  Widget _ring(BuildContext context, double width, List<HoldingShare> shares) {
    final key = ShareKey(
      shares: shares,
      names: book.shortNames(),
      onOthers: onOthers,
    );
    final left = width - key.widthIn(context) - Space.s4;
    final beside = !largeText(context) && left >= _smallest;
    final size = beside ? math.min(left, _largest) : _largest;
    final fits =
        wordsWidth(context, book.money(book.reads.marketValue), _inRing) *
            FigureScale.card <=
        ShareRing.roomIn(size);
    final ring = ShareRing(
      shares: shares,
      size: size,
      child: fits ? _worth(_inRing) : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!fits) ...[_worth(_alone), const SizedBox(height: Space.s3)],
        if (beside)
          Row(
            children: [
              ring,
              const SizedBox(width: Space.s4),
              Expanded(child: key),
            ],
          )
        else ...[
          Center(child: ring),
          const SizedBox(height: Space.s3),
          key,
        ],
      ],
    );
  }

  /// How wide the ring may be: large enough to tell its parts by, and no
  /// larger than leaves the page to the holdings.
  static const _smallest = 96.0;
  static const _largest = 136.0;

  /// 市值 over what the holdings are worth.
  Widget _worth(TextStyle style) {
    final value = book.reads.marketValue;
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const OneLine(
            InvestWords.marketValue,
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
          OneLine(
            book.money(value),
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            semanticsLabel: book.spoken(value, sense: AmountSense.plain),
            style: style,
          ),
        ],
      ),
    );
  }

  /// 10/8 +12,000 · +0.8%: the day of the closes and the book's move on
  /// it, shrunk to the page with large text rather than cut short; a dash
  /// when no stock's move on it is known, rather than a move of zero.
  Widget _day(DateTime quoted) {
    final day = book.reads.dayChange;
    final before = book.reads.worthBeforeDay;
    final known = before != 0;
    final moved = known
        ? '${book.orDots(signed(day))} · ${book.percent(day, before)}'
        : '—';
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Pill(
        '${tradingDayWord(quoted, today: book.view.today)} $moved',
        amount: known ? day : null,
        sense: AmountSense.market,
        hidden: book.view.amountsHidden,
        color: book.tone(day),
      ),
    );
  }

  Widget _figures() {
    final cost = book.reads.costBasis;
    final gain = book.reads.marketValue - cost;
    final realized = book.reads.realizedGain;
    final rate = book.reads.returns.rate();
    return FigureColumns([
      FigureColumn(
        label: InvestWords.unrealized,
        value: book.orDots(signed(gain)),
        spoken: book.spoken(gain, sense: AmountSense.gain),
        color: _tone(gain),
        sub: book.percent(gain, cost),
      ),
      FigureColumn(
        label: InvestWords.realizedHead,
        value: book.orDots(signed(realized)),
        spoken: book.spoken(realized, sense: AmountSense.gain),
        color: _tone(realized),
      ),
      FigureColumn(
        label: InvestWords.yearly,
        value: rate == null ? '—' : book.ratio(rate),
        color: _tone(rate ?? 0),
        sub: switch (rate) {
          null when book.reads.returns.tooShort() => InvestWords.tooShort,
          null => InvestWords.tooLittle,
          _ when book.reads.returns.leavesOutStarting =>
            InvestWords.withoutStarting,
          _ when book.reads.returns.leavesOutUndated =>
            InvestWords.withoutUndated,
          _ => InvestWords.withDividends,
        },
      ),
    ]);
  }

  /// [InvestmentsPageBook.tone], the page's ink left as it is while
  /// amounts are hidden.
  Color? _tone(num value) => book.view.amountsHidden ? null : book.tone(value);
}
